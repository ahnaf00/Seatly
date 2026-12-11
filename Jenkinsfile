pipeline {
    agent any
    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 150, unit: 'MINUTES')
    }
    parameters {
        choice(name: 'PROD_MODE', choices: ['off', 'dry-run', 'deploy'], description: 'off: DEV only (polled builds). dry-run: real ECR copy and release record, then a server-side dry run on PROD plus one synthetic booking on the live release. deploy: deploy the tagged release to PROD.')
        string(name: 'PROD_RELEASE_TAG', defaultValue: '', trim: true, description: 'v1.0.<n> tag on this commit. Required for deploy, optional for dry-run.')
    }
    stages {
        stage('Checkout') {
            steps {
                deleteDir()
                checkout scm
                // Jenkins runs with UMask 0077; give the checkout normal git modes so the
                // non-root users inside the built images can read the copied source.
                sh 'chmod -R go+rX .'
                script {
                    env.SEATLY_SOURCE = pwd()
                    env.SEATLY_COMMIT = sh(script: 'git rev-parse HEAD', returnStdout: true).trim()
                    currentBuild.description = env.SEATLY_COMMIT
                }
                echo "Revision ${env.SEATLY_COMMIT}"
            }
        }
        stage('Tests') {
            steps {
                sh 'bash infra/vagrant/jenkins/test.sh'
                sh 'for suite in event-service booking-service payment-service ticket-worker seatly-web; do test -s "ci-results/tests/$suite.xml" || exit 1; done'
            }
            post {
                always {
                    script {
                        def tests = junit testResults: 'ci-results/tests/*.xml', allowEmptyResults: true
                        if (tests.failCount > 0) error('Test gate failed')
                    }
                }
            }
        }
        stage('Build once') {
            steps { sh 'bash deploy/kubernetes/scripts/dev-build-push.sh build' }
        }
        stage('Trivy gate') {
            steps { sh 'python3 infra/vagrant/jenkins/scan.py' }
            post { always { archiveArtifacts artifacts: 'ci-results/trivy/*,infra/vagrant/jenkins/triage.json' } }
        }
        stage('Publish and preserve manifests') {
            steps {
                script {
                    if (env.JOB_NAME != 'seatly-dev') error('Gate demonstration jobs cannot publish')
                }
                sh 'bash deploy/kubernetes/scripts/dev-build-push.sh publish'
                archiveArtifacts artifacts: 'deploy/kubernetes/overlays/dev/release/manifests/*.json,deploy/kubernetes/overlays/dev/release/digest-record.json', fingerprint: true
            }
        }
        stage('DEV deploy') {
            steps {
                withCredentials([string(credentialsId: 'seatly-deploy', variable: 'SEATLY_TOKEN')]) {
                    sh 'bash infra/vagrant/jenkins/with-kube.sh bash deploy/kubernetes/scripts/dev-deploy.sh pipeline'
                }
            }
        }
        stage('DEV smoke and digest trace') {
            steps {
                withCredentials([string(credentialsId: 'seatly-deploy', variable: 'SEATLY_TOKEN')]) {
                    sh 'bash infra/vagrant/jenkins/with-kube.sh python3 infra/vagrant/jenkins/smoke.py'
                }
                archiveArtifacts artifacts: 'ci-results/smoke/*'
            }
        }
        stage('PROD preflight') {
            when { expression { params.PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                sh '''
                    case "$PROD_MODE:$PROD_RELEASE_TAG" in
                        dry-run:) ;;
                        dry-run:v1.0.*|deploy:v1.0.*)
                            case "${PROD_RELEASE_TAG#v1.0.}" in
                                ''|*[!0123456789]*)
                                    echo 'PROD_RELEASE_TAG must match v1.0.<digits>.' >&2
                                    exit 1
                                    ;;
                            esac
                            if ! tagged_commit=$(git rev-parse --verify "refs/tags/$PROD_RELEASE_TAG^{commit}" 2>/dev/null) || [ "$tagged_commit" != "$SEATLY_COMMIT" ]; then
                                echo 'PROD_RELEASE_TAG must be an existing tag on this commit; push the tag, then rebuild.' >&2
                                exit 1
                            fi
                            ;;
                        *)
                            echo 'Use dry-run with an optional v1.0.<digits> tag or deploy with a required v1.0.<digits> tag.' >&2
                            exit 1
                            ;;
                    esac
                    echo "PROD mode $PROD_MODE for $SEATLY_COMMIT"
                '''
            }
        }
        stage('PROD promote to ECR') {
            when { expression { params.PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
                    sh 'mkdir -p ci-results/prod && bash deploy/kubernetes/scripts/promote-to-ecr.sh "$WORKSPACE/ci-results/prod/promotion-$SEATLY_COMMIT.json"'
                }
            }
        }
        stage('PROD release record') {
            when { expression { params.PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
                    sh 'bash deploy/kubernetes/scripts/prod-release.sh "$WORKSPACE/ci-results/prod/promotion-$SEATLY_COMMIT.json"'
                }
                archiveArtifacts artifacts: 'ci-results/prod/promotion-*.json,deploy/kubernetes/overlays/prod/release/*', fingerprint: true
            }
        }
        stage('PROD approval') {
            when { expression { params.PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                script {
                    def revision = sh(script: "sed -n 's/^APP_REVISION=//p' deploy/kubernetes/overlays/prod/release/revision.env", returnStdout: true).trim()
                    timeout(time: 30, unit: 'MINUTES') {
                        env.SEATLY_CONFIRM_REVISION = input(message: "Approve PROD ${params.PROD_MODE} of ${revision}?", ok: 'Approve', parameters: [string(name: 'CONFIRM_REVISION', defaultValue: '', trim: true, description: "Type ${revision} to approve.")])
                    }
                }
            }
        }
        stage('PROD deploy over SSM') {
            when { expression { params.PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY'), string(credentialsId: 'seatly-prod-instance', variable: 'SEATLY_PROD_INSTANCE')]) {
                    withEnv(["SEATLY_DRY_RUN=${params.PROD_MODE == 'dry-run' ? '1' : '0'}", "SEATLY_RELEASE_TAG=${params.PROD_RELEASE_TAG ?: ''}"]) {
                        sh 'bash deploy/kubernetes/scripts/prod-deploy-ssm.sh'
                    }
                }
            }
            post {
                always {
                    archiveArtifacts artifacts: 'ci-results/prod/*', allowEmptyArchive: true
                }
            }
        }
    }
}
