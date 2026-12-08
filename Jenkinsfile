pipeline {
    agent any
    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 150, unit: 'MINUTES')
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
        // D7-02 / D8-01: ECR copy, release tag and approval.
        // D7-02 / D8-01: PROD deploy, verify and rollback.
    }
}
