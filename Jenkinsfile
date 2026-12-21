pipeline {
    agent any
    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 150, unit: 'MINUTES')
    }
    parameters {
        choice(name: 'PROD_MODE', choices: ['off', 'dry-run', 'deploy', 'rollback-dry-run', 'rollback'], description: 'off: run DEV. A polled build with a v1.0.<n> tag continues to PROD in the release window. dry-run: real ECR copy and release record, then a server-side dry run on PROD plus one synthetic booking on the live release. deploy: deploy the tagged release to PROD. rollback-dry-run: check the manual rollback to the previous release saved on the PROD node, without changing PROD. rollback: manual rollback, re-apply the previous release saved on the PROD node (#660613).')
        string(name: 'PROD_RELEASE_TAG', defaultValue: '', trim: true, description: 'v1.0.<n> tag on this commit. Required for deploy, optional for dry-run, must be empty for rollback-dry-run and rollback.')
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
                    env.SEATLY_PROD_MODE = params.PROD_MODE ?: 'off'
                    env.SEATLY_PROD_TAG = params.PROD_RELEASE_TAG ?: ''
                    env.SEATLY_AUTO_RELEASE = 'false'
                    currentBuild.description = env.SEATLY_COMMIT
                }
                echo "Revision ${env.SEATLY_COMMIT}"
            }
        }
        stage('Tests') {
            when { expression { !(params.PROD_MODE in ['rollback-dry-run', 'rollback']) } }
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
            when { expression { !(params.PROD_MODE in ['rollback-dry-run', 'rollback']) } }
            steps { sh 'bash deploy/kubernetes/scripts/dev-build-push.sh build' }
        }
        stage('Trivy gate') {
            when { expression { !(params.PROD_MODE in ['rollback-dry-run', 'rollback']) } }
            steps { sh 'python3 infra/vagrant/jenkins/scan.py' }
            post { always { archiveArtifacts artifacts: 'ci-results/trivy/*,infra/vagrant/jenkins/triage.json' } }
        }
        stage('Publish and preserve manifests') {
            when { expression { !(params.PROD_MODE in ['rollback-dry-run', 'rollback']) } }
            steps {
                script {
                    if (env.JOB_NAME != 'seatly-dev') error('Gate demonstration jobs cannot publish')
                }
                sh 'bash deploy/kubernetes/scripts/dev-build-push.sh publish'
                archiveArtifacts artifacts: 'deploy/kubernetes/overlays/dev/release/manifests/*.json,deploy/kubernetes/overlays/dev/release/digest-record.json', fingerprint: true
            }
        }
        stage('DEV deploy') {
            when { expression { !(params.PROD_MODE in ['rollback-dry-run', 'rollback']) } }
            steps {
                withCredentials([string(credentialsId: 'seatly-deploy', variable: 'SEATLY_TOKEN')]) {
                    sh 'bash infra/vagrant/jenkins/with-kube.sh bash deploy/kubernetes/scripts/dev-deploy.sh pipeline'
                }
            }
        }
        stage('DEV smoke and digest trace') {
            when { expression { !(params.PROD_MODE in ['rollback-dry-run', 'rollback']) } }
            steps {
                withCredentials([string(credentialsId: 'seatly-deploy', variable: 'SEATLY_TOKEN')]) {
                    sh 'bash infra/vagrant/jenkins/with-kube.sh python3 infra/vagrant/jenkins/smoke.py'
                }
                archiveArtifacts artifacts: 'ci-results/smoke/*'
            }
        }
        stage('PROD release decision') {
            when {
                expression {
                    (params.PROD_MODE ?: 'off') == 'off' &&
                        !currentBuild.getBuildCauses('hudson.triggers.SCMTrigger$SCMTriggerCause').isEmpty()
                }
            }
            steps {
                withCredentials([gitUsernamePassword(credentialsId: 'seatly-git')]) {
                    script {
                        def tag = sh(script: 'bash deploy/kubernetes/scripts/prod-auto-release.sh', returnStdout: true).trim()
                        if (tag) {
                            env.SEATLY_PROD_MODE = 'deploy'
                            env.SEATLY_PROD_TAG = tag
                            env.SEATLY_AUTO_RELEASE = 'true'
                            currentBuild.description = "${currentBuild.description} ${tag}"
                            echo "${tag} passed the DEV gates and is promoted automatically to PROD."
                        }
                    }
                }
            }
        }
        stage('PROD preflight') {
            when { expression { env.SEATLY_PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                sh '''
                    case "$SEATLY_PROD_MODE:$SEATLY_PROD_TAG" in
                        dry-run:) ;;
                        dry-run:v1.0.*|deploy:v1.0.*)
                            case "${SEATLY_PROD_TAG#v1.0.}" in
                                ''|*[!0123456789]*)
                                    echo 'PROD_RELEASE_TAG must match v1.0.<digits>.' >&2
                                    exit 1
                                    ;;
                            esac
                            if ! tagged_commit=$(git rev-parse --verify "refs/tags/$SEATLY_PROD_TAG^{commit}" 2>/dev/null) || [ "$tagged_commit" != "$SEATLY_COMMIT" ]; then
                                echo 'PROD_RELEASE_TAG must be an existing tag on this commit; push the tag, then rebuild.' >&2
                                exit 1
                            fi
                            ;;
                        *)
                            echo 'Use dry-run with an optional v1.0.<digits> tag or deploy with a required v1.0.<digits> tag.' >&2
                            exit 1
                            ;;
                    esac
                    echo "PROD mode $SEATLY_PROD_MODE for $SEATLY_COMMIT"
                '''
            }
        }
        stage('PROD promote to ECR') {
            when { expression { env.SEATLY_PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
                    sh 'mkdir -p ci-results/prod && bash deploy/kubernetes/scripts/promote-to-ecr.sh "$WORKSPACE/ci-results/prod/promotion-$SEATLY_COMMIT.json"'
                }
            }
        }
        stage('PROD release record') {
            when { expression { env.SEATLY_PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
                    sh 'bash deploy/kubernetes/scripts/prod-release.sh "$WORKSPACE/ci-results/prod/promotion-$SEATLY_COMMIT.json"'
                }
                archiveArtifacts artifacts: 'ci-results/prod/promotion-*.json,deploy/kubernetes/overlays/prod/release/*', fingerprint: true
            }
        }
        stage('PROD approval') {
            when { expression { env.SEATLY_PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                script {
                    def revision = sh(script: "sed -n 's/^APP_REVISION=//p' deploy/kubernetes/overlays/prod/release/revision.env", returnStdout: true).trim()
                    if (env.SEATLY_AUTO_RELEASE == 'true') {
                        env.SEATLY_CONFIRM_REVISION = revision
                        echo "PROD approval: standing approval, ${env.SEATLY_PROD_TAG} (${revision}) passed the DEV gates."
                    } else {
                        timeout(time: 30, unit: 'MINUTES') {
                            env.SEATLY_CONFIRM_REVISION = input(message: "Approve PROD ${env.SEATLY_PROD_MODE} of ${revision}?", ok: 'Approve', parameters: [string(name: 'CONFIRM_REVISION', defaultValue: '', trim: true, description: "Type ${revision} to approve.")])
                        }
                    }
                }
            }
        }
        stage('PROD deploy over SSM') {
            when { expression { env.SEATLY_PROD_MODE in ['dry-run', 'deploy'] } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY'), string(credentialsId: 'seatly-prod-instance', variable: 'SEATLY_PROD_INSTANCE')]) {
                    withEnv(["SEATLY_DRY_RUN=${env.SEATLY_PROD_MODE == 'dry-run' ? '1' : '0'}", "SEATLY_RELEASE_TAG=${env.SEATLY_PROD_TAG ?: ''}"]) {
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
        stage('PROD rollback preflight') {
            when { expression { params.PROD_MODE in ['rollback-dry-run', 'rollback'] } }
            steps {
                sh '''
                    if [ -n "$PROD_RELEASE_TAG" ]; then
                        echo 'The manual rollback takes no PROD_RELEASE_TAG; leave it empty.' >&2
                        exit 1
                    fi
                    echo "PROD mode $PROD_MODE: re-apply the previous release saved on the PROD node"
                '''
            }
        }
        stage('PROD rollback approval') {
            when { expression { params.PROD_MODE in ['rollback-dry-run', 'rollback'] } }
            steps {
                script {
                    timeout(time: 30, unit: 'MINUTES') {
                        env.SEATLY_CONFIRM_REVISION = input(message: "Approve PROD ${params.PROD_MODE} to the previous release?", ok: 'Approve', parameters: [string(name: 'CONFIRM_REVISION', defaultValue: '', trim: true, description: 'Type the revision to roll back to: the previous release revision saved on the PROD node.')])
                    }
                }
            }
        }
        stage('PROD manual rollback over SSM') {
            when { expression { params.PROD_MODE in ['rollback-dry-run', 'rollback'] } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY'), string(credentialsId: 'seatly-prod-instance', variable: 'SEATLY_PROD_INSTANCE')]) {
                    withEnv(['SEATLY_ROLLBACK=1', "SEATLY_DRY_RUN=${params.PROD_MODE == 'rollback-dry-run' ? '1' : '0'}"]) {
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
