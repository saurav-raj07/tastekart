pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
        timeout(time: 30, unit: 'MINUTES')
    }

    environment {
        AWS_REGION = 'ap-southeast-2'
        EKS_CLUSTER_NAME = 'tastekart-prod'
        IMAGE_TAG = "build-${BUILD_NUMBER}"
    }

    stages {
        stage('Checkout repository') {
            steps {
                // Jenkins clones the repository configured in the Pipeline from SCM job.
                // No repository copy or manual git command is required on the Jenkins VM.
                deleteDir()
                checkout scm
            }
        }

        stage('Verify checkout') {
            steps {
                sh '''#!/usr/bin/env bash
                    set -euo pipefail
                    test -d backend
                    test -d frontend
                    test -d deploy
                    test -f docker-compose.yml
                    test -f deploy/kubernetes/deployments.yaml
                    git status --short
                    git rev-parse --short HEAD
                '''
            }
        }

        stage('Application checks') {
            steps {
                sh '''#!/usr/bin/env bash
                    set -euo pipefail
                    python3 -m compileall -q backend
                    for file in $(find frontend/scripts -type f -name '*.js' | sort); do
                        node --check "$file"
                    done
                    docker compose config --quiet
                '''
            }
        }
    }

    post {
        success {
            echo "Repository checkout and application checks passed for ${env.GIT_COMMIT ?: 'the configured revision'}."
        }
        failure {
            echo 'Repository checkout or application checks failed. Review the stage logs.'
        }
        always {
            deleteDir()
        }
    }
}
