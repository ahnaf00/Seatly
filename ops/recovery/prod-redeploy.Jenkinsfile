// #660626 Redeploy an archived PROD release after node replacement. This job builds nothing.
// The default dry-run needs a running release, so use it before the rebuild. It cannot run on an empty new node.
pipeline {
    agent any
    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 150, unit: 'MINUTES')
    }
    parameters {
        choice(name: 'MODE', choices: ['dry-run', 'deploy'], description: 'Check the running release or deploy the archived release.')
        string(name: 'RELEASE_TAG', defaultValue: '', trim: true, description: 'Tag of the released commit (v1.0.<digits>).')
        string(name: 'SOURCE_BUILD', defaultValue: '', trim: true, description: 'Number of the seatly-dev build that archived the release.')
    }
    stages {
        stage('Checkout') {
            steps {
                script {
                    if (!((params?.RELEASE_TAG ?: '') ==~ /^v1\.0\.[0-9]+$/)) {
                        error('RELEASE_TAG must match v1.0.<digits>.')
                    }
                    if (!((params?.SOURCE_BUILD ?: '') ==~ /^[1-9][0-9]*$/)) {
                        error('SOURCE_BUILD must be a positive build number with no leading zero.')
                    }
                    if (!(params.MODE in ['dry-run', 'deploy'])) {
                        error('MODE must be dry-run or deploy.')
                    }
                    deleteDir()
                    def ref = "refs/tags/${params.RELEASE_TAG}"
                    def scmVars = checkout([$class: 'GitSCM', branches: [[name: ref]],
                        extensions: [[$class: 'CloneOption', honorRefspec: true, noTags: false]],
                        userRemoteConfigs: [[url: 'https://github.com/ahnaf00/Seatly.git', credentialsId: 'seatly-git',
                                             refspec: "+${ref}:${ref}"]]])
                    env.TAG_COMMIT = scmVars.GIT_COMMIT
                }
                sh 'chmod -R go+rX .'
            }
        }
        stage('Archived release') {
            steps {
                sh '''#!/usr/bin/env bash
set -euo pipefail
fail() { echo "$1" >&2; exit 1; }
release=deploy/kubernetes/overlays/prod/release
archive="$JENKINS_HOME/jobs/seatly-dev/builds/$SOURCE_BUILD/archive/$release"
[[ -d $archive && ! -L $archive ]] || fail 'Expected an archived release directory.'
shopt -s dotglob nullglob
files=(kustomization.yaml revision.env promotion.json)
entries=("$archive"/*)
(( ${#entries[@]} == ${#files[@]} )) || fail 'Expected exactly three archived release files.'
for file in "${files[@]}"; do
    path="$archive/$file"
    [[ -f $path && ! -L $path && -s $path ]] || fail "Expected a nonempty regular $file."
done
[[ ! -L $release ]] || fail 'The release directory is a symlink.'
mkdir -p -- "$release"
entries=("$release"/*)
(( ${#entries[@]} == 0 )) || fail 'The checkout release directory must be empty.'
for file in "${files[@]}"; do
    cp -- "$archive/$file" "$release/"
done
python3 - "$release" <<'PY'
import json
import os
import re
import sys
from pathlib import Path

import yaml

release = Path(sys.argv[1])
revision_text = (release / "revision.env").read_text(encoding="ascii")
match = re.fullmatch(r"APP_REVISION=([0-9a-f]{7,40})\\n?", revision_text)
if not match or not os.environ["TAG_COMMIT"].startswith(match[1]):
    sys.exit("The archived APP_REVISION must be a prefix of the tagged commit.")

try:
    manifest = yaml.safe_load((release / "kustomization.yaml").read_text(encoding="utf-8"))
    promotions = json.loads((release / "promotion.json").read_text(encoding="utf-8"))
except (ValueError, yaml.YAMLError):
    sys.exit("Cannot parse the archived manifest or promotion record.")

services = ("event-service", "booking-service", "payment-service", "ticket-worker", "seatly-web")
images = manifest.get("images") if isinstance(manifest, dict) else None
if not isinstance(images, list) or not all(isinstance(row, dict) for row in images):
    sys.exit("Expected an image list in the release manifest.")
if (not isinstance(promotions, list) or len(promotions) != len(services)
        or not all(isinstance(row, dict) for row in promotions)):
    sys.exit("Expected five promotion records.")

digests = {}
for service in services:
    promoted = [row for row in promotions if row.get("service") == service]
    declared = [row.get("digest") for row in images if row.get("name") == service]
    if len(promoted) != 1 or len(declared) != 1:
        sys.exit(f"Expected one promotion record and one manifest image for {service}.")
    digest = declared[0]
    if (not isinstance(digest, str) or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest)
            or not digest == promoted[0].get("dev_digest") == promoted[0].get("ecr_digest")):
        sys.exit(f"Invalid or mismatched digest for {service}.")
    digests[service] = digest

print("Tag", os.environ["RELEASE_TAG"], "revision", match[1])
for service, digest in digests.items():
    print(service, digest)
PY
'''
            }
        }
        stage('Approval') {
            steps {
                script {
                    def revision = sh(script: 'cut -d= -f2 deploy/kubernetes/overlays/prod/release/revision.env', returnStdout: true).trim()
                    timeout(time: 30, unit: 'MINUTES') {
                        def typed = input(message: "Approve PROD ${params.MODE} of ${params.RELEASE_TAG} (${revision})?",
                            ok: 'Approve', parameters: [string(name: 'CONFIRM_REVISION', defaultValue: '',
                                trim: true, description: "Type ${revision} to approve.")])
                        if (typed != revision) {
                            error('The confirmation must equal APP_REVISION.')
                        }
                        env.SEATLY_CONFIRM_REVISION = typed
                    }
                }
            }
        }
        stage('PROD deploy over SSM') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'seatly-aws-ci', usernameVariable: 'AWS_ACCESS_KEY_ID', passwordVariable: 'AWS_SECRET_ACCESS_KEY'),
                                 string(credentialsId: 'seatly-prod-instance', variable: 'SEATLY_PROD_INSTANCE')]) {
                    withEnv(['SEATLY_ROLLBACK=0', "SEATLY_DRY_RUN=${params.MODE == 'dry-run' ? '1' : '0'}",
                             "SEATLY_RELEASE_TAG=${params.RELEASE_TAG}"]) {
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
