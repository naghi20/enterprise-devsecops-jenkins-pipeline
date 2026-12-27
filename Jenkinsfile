// Pin the shared library to a reviewed tag or commit.
// Replace REPLACE_ME_PINNED_VERSION before the first real run.
@Library('slack@REPLACE_ME_PINNED_VERSION') _

pipeline {
    // Builds must never run on the Jenkins controller.
    // Use a short-lived agent that is deleted after the build.
    agent { label 'REPLACE_ME_EPHEMERAL_AGENT_LABEL' }

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '50', artifactNumToKeepStr: '20'))
        skipDefaultCheckout(true)
    }

    parameters {
        string(
            name: 'CHANGE_TICKET',
            defaultValue: '',
            description: 'Required for production promotion. Example format: CHG-12345'
        )
        booleanParam(
            name: 'PROMOTE_TO_PROD',
            defaultValue: false,
            description: 'Set to true only for an approved production release from the protected main branch.'
        )
    }

    environment {
        // Application identity placeholders.
        APP_NAME = 'numeric-app'
        DEPLOYMENT_NAME = 'devsecops'
        CONTAINER_NAME = 'devsecops-container'
        SERVICE_NAME = 'devsecops-svc'

        // Private registry placeholder. Replace with your Harbor, ECR, ACR,
        // Google Artifact Registry, or internal registry address.
        REGISTRY = 'registry.example.com'
        IMAGE_REPOSITORY = 'registry.example.com/numeric-app'

        // HTTPS application placeholders. Replace with real DNS names.
        DEV_APPLICATION_URL = 'https://dev.example.com'
        PROD_APPLICATION_URL = 'https://app.example.com'
        APPLICATION_URI = '/increment/99'

        // SonarQube HTTPS placeholder. The token comes from Jenkins credentials.
        SONAR_HOST_URL = 'https://sonar.example.com'
        SONAR_PROJECT_KEY = 'numeric-application'

        // Dedicated namespaces. Never deploy this application to default.
        DEV_NAMESPACE = 'numeric-app-dev'
        PROD_NAMESPACE = 'numeric-app-prod'

        // Helm chart placeholder. The chart must accept image.repository,
        // image.tag, and image.digest values.
        HELM_CHART_PATH = 'REPLACE_ME_HELM_CHART_PATH'
        DEV_VALUES_FILE = 'REPLACE_ME_VALUES_DEV_FILE'
        PROD_VALUES_FILE = 'REPLACE_ME_VALUES_PROD_FILE'

        // Evidence folders. Every gate writes its report here.
        REPORT_DIR = 'reports'
        SBOM_DIR = 'sbom'
        PROVENANCE_DIR = 'provenance'
    }

    stages {

        stage('Checkout and Verify Source') {
            steps {
                checkout scm
                script {
                    // The image tag is the exact Git commit, so the image can
                    // always be traced back to the reviewed source code.
                    env.GIT_COMMIT_SHORT = env.GIT_COMMIT.take(12)
                    env.IMAGE_TAG = env.GIT_COMMIT
                    env.IMAGE_REF = "${env.IMAGE_REPOSITORY}:${env.IMAGE_TAG}"
                    echo "Building commit ${env.GIT_COMMIT} on branch ${env.BRANCH_NAME}"
                }
                sh 'mkdir -p reports sbom provenance'
            }
        }

        // Stage 1 in the course order.
        stage('Build Artifact - Maven') {
            steps {
                // Tests are not skipped for the artifact that may be promoted.
                // The next stage still runs the full unit-test gate explicitly.
                sh 'mvn -B clean package'
                archiveArtifacts artifacts: 'target/*.jar', fingerprint: true
            }
        }

        // Stage 2 in the course order.
        stage('Unit Tests - JUnit and JaCoCo') {
            steps {
                sh 'mvn -B test'
            }
        }

        // Stage 3 in the course order.
        stage('Mutation Tests - PIT') {
            steps {
                sh 'mvn -B org.pitest:pitest-maven:mutationCoverage'
            }
        }

        // Stage 4 in the course order.
        stage('SonarQube - SAST') {
            steps {
                withSonarQubeEnv('REPLACE_ME_SONARQUBE_SERVER_NAME') {
                    withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                        sh '''
                            set -eu
                            mvn -B org.sonarsource.scanner.maven:sonar-maven-plugin:REPLACE_ME_PINNED_VERSION:sonar \
                              -Dsonar.projectKey="${SONAR_PROJECT_KEY}" \
                              -Dsonar.host.url="${SONAR_HOST_URL}" \
                              -Dsonar.token="${SONAR_TOKEN}"
                        '''
                    }
                }
                script {
                    timeout(time: 10, unit: 'MINUTES') {
                        def qualityGate = waitForQualityGate abortPipeline: true
                        echo "SonarQube quality gate status: ${qualityGate.status}"
                    }
                }
            }
        }

        // Stage 5 in the course order.
        // Jenkins parallel stages collect every branch exit code correctly.
        stage('Vulnerability Scan - Docker') {
            parallel {
                stage('Dependency Scan') {
                    steps {
                        sh 'mvn -B dependency-check:check -Dformat=ALL'
                    }
                }
                stage('Trivy Base Image Scan') {
                    steps {
                        // This script must scan the pinned base image from the
                        // Dockerfile and must exit non-zero on policy failure.
                        sh 'bash trivy-docker-image-scan.sh'
                    }
                }
                stage('OPA Conftest Dockerfile Scan') {
                    steps {
                        sh 'conftest test --policy opa-docker-security.rego Dockerfile'
                    }
                }
            }
        }

        // Stage 6 in the course order.
        stage('Docker Build and Push') {
            steps {
                script {
                    // Build without privilege escalation on the ephemeral agent.
                    sh "docker build --pull -t ${env.IMAGE_REF} ."

                    // Scan the final built image, not only the base image.
                    sh """
                        trivy image \
                          --timeout 15m \
                          --skip-version-check \
                          --exit-code 1 \
                          --severity HIGH,CRITICAL \
                          --ignore-unfixed \
                          --format json \
                          --output reports/trivy-image.json \
                          ${env.IMAGE_REF}
                    """

                    // Create the SBOM before promotion, so the package list is
                    // stored with the exact image that was scanned.
                    sh "syft ${env.IMAGE_REF} -o spdx-json=sbom/sbom.spdx.json"

                    // Log in only for the push step. The password is injected
                    // by Jenkins and is masked in the log.
                    withCredentials([usernamePassword(
                        credentialsId: 'registry-credentials',
                        usernameVariable: 'REGISTRY_USER',
                        passwordVariable: 'REGISTRY_PASSWORD'
                    )]) {
                        sh '''
                            set -eu
                            echo "${REGISTRY_PASSWORD}" | docker login "${REGISTRY}" \
                              --username "${REGISTRY_USER}" --password-stdin
                        '''
                        sh "docker push ${env.IMAGE_REF}"
                    }

                    // Capture the digest after push. From this point, DEV and
                    // PROD must promote this digest, not a movable tag.
                    env.IMAGE_DIGEST_REF = sh(
                        script: "docker image inspect --format='{{index .RepoDigests 0}}' ${env.IMAGE_REF}",
                        returnStdout: true
                    ).trim()
                    env.IMAGE_DIGEST = env.IMAGE_DIGEST_REF.split('@')[1]
                    echo "Promoted image digest: ${env.IMAGE_DIGEST_REF}"
                    writeFile file: 'provenance/image-digest.txt', text: "${env.IMAGE_DIGEST_REF}\n"

                    // Sign the digest and attach SBOM and provenance evidence.
                    // The signing key stays in Jenkins credentials or Vault.
                    withCredentials([file(credentialsId: 'cosign-private-key', variable: 'COSIGN_KEY_FILE')]) {
                        sh """
                            cosign sign --key "\${COSIGN_KEY_FILE}" --yes ${env.IMAGE_DIGEST_REF}
                            cosign attest --key "\${COSIGN_KEY_FILE}" --yes \
                              --type spdxjson \
                              --predicate sbom/sbom.spdx.json \
                              ${env.IMAGE_DIGEST_REF}
                        """
                    }
                    sh """
                        cat > provenance/provenance.json <<EOF
                        {
                          "builder": { "id": "${env.JENKINS_URL}" },
                          "buildType": "jenkins-declarative-pipeline",
                          "invocation": {
                            "configSource": {
                              "uri": "${env.GIT_URL}",
                              "digest": { "sha1": "${env.GIT_COMMIT}" },
                              "entryPoint": "Jenkinsfile"
                            }
                          },
                          "metadata": {
                            "buildInvocationId": "${env.BUILD_TAG}",
                            "completeness": { "parameters": true, "environment": false, "materials": true },
                            "reproducible": false
                          },
                          "materials": [
                            {
                              "uri": "${env.GIT_URL}",
                              "digest": { "sha1": "${env.GIT_COMMIT}" }
                            }
                          ]
                        }
                        EOF
                    """
                    withCredentials([file(credentialsId: 'cosign-private-key', variable: 'COSIGN_KEY_FILE')]) {
                        sh """
                            cosign attest --key "\${COSIGN_KEY_FILE}" --yes \
                              --type slsaprovenance \
                              --predicate provenance/provenance.json \
                              ${env.IMAGE_DIGEST_REF}
                        """
                    }

                    // Verify the signature before any deployment is allowed.
                    withCredentials([file(credentialsId: 'cosign-public-key', variable: 'COSIGN_PUBLIC_KEY_FILE')]) {
                        sh "cosign verify --key \"\${COSIGN_PUBLIC_KEY_FILE}\" ${env.IMAGE_DIGEST_REF}"
                    }
                }
            }
        }

        // Stage 7 in the course order.
        stage('Vulnerability Scan - Kubernetes') {
            parallel {
                stage('OPA Conftest Kubernetes Scan') {
                    steps {
                        sh 'conftest test --policy opa-k8s-security.rego k8s_deployment_service.yaml'
                    }
                }
                stage('Kubesec Scan') {
                    steps {
                        // Kubesec runs locally. Private YAML is never sent to a
                        // public scanning API.
                        sh '''
                            set -eu
                            kubesec scan k8s_deployment_service.yaml > reports/kubesec-report.json
                            score=$(jq -r '[.[] | select(.object | startswith("Deployment/")) | .score] | max // 0' reports/kubesec-report.json)
                            echo "Kubesec score: ${score}"
                            if [ "${score}" -lt 5 ]; then
                              echo "Kubesec gate failed because the score is below 5."
                              exit 1
                            fi
                        '''
                    }
                }
                stage('Trivy Kubernetes Scan') {
                    steps {
                        sh '''
                            trivy config \
                              --timeout 15m \
                              --skip-version-check \
                              --exit-code 1 \
                              --severity HIGH,CRITICAL \
                              --format json \
                              --output reports/trivy-kubernetes.json \
                              k8s_deployment_service.yaml
                        '''
                    }
                }
            }
        }

        // Stage 8 in the course order.
        // Deployment runs first. Rollout status runs second. They are not parallel.
        stage('K8S Deployment - DEV') {
            steps {
                withCredentials([file(credentialsId: 'kubeconfig-dev', variable: 'KUBECONFIG_FILE')]) {
                    sh """
                        set -eu
                        export KUBECONFIG="\${KUBECONFIG_FILE}"
                        helm upgrade --install ${env.APP_NAME} ${env.HELM_CHART_PATH} \
                          --namespace ${env.DEV_NAMESPACE} \
                          --values ${env.DEV_VALUES_FILE} \
                          --set image.repository=${env.IMAGE_REPOSITORY} \
                          --set image.tag=${env.IMAGE_TAG} \
                          --set image.digest=${env.IMAGE_DIGEST} \
                          --atomic \
                          --wait \
                          --timeout 5m
                        kubectl rollout status deployment/${env.DEPLOYMENT_NAME} \
                          --namespace ${env.DEV_NAMESPACE} \
                          --timeout=5m
                        kubectl get pods,service \
                          --namespace ${env.DEV_NAMESPACE}
                    """
                }
            }
        }

        // Stage 9 in the course order.
        stage('Integration Tests - DEV') {
            steps {
                script {
                    try {
                        withEnv(["APPLICATION_URL=${env.DEV_APPLICATION_URL}"]) {
                            sh 'bash integration-test.sh'
                        }
                    } catch (err) {
                        echo 'DEV integration tests failed, so the DEV deployment will be rolled back.'
                        withCredentials([file(credentialsId: 'kubeconfig-dev', variable: 'KUBECONFIG_FILE')]) {
                            sh """
                                export KUBECONFIG="\${KUBECONFIG_FILE}"
                                kubectl rollout undo deployment/${env.DEPLOYMENT_NAME} \
                                  --namespace ${env.DEV_NAMESPACE}
                                kubectl rollout status deployment/${env.DEPLOYMENT_NAME} \
                                  --namespace ${env.DEV_NAMESPACE} \
                                  --timeout=5m
                            """
                        }
                        throw err
                    }
                }
            }
        }

        // Stage 10 in the course order.
        stage('OWASP ZAP - DAST') {
            steps {
                // The ZAP script must use approved test data, must not attack
                // production, and must write reports/zap-report.html and
                // reports/zap-report.json before it returns its exit code.
                withEnv(["APPLICATION_URL=${env.DEV_APPLICATION_URL}"]) {
                    sh 'bash zap.sh'
                }
            }
        }

        // Stage 11 in the course order.
        // Production promotion is allowed only from the protected main branch,
        // only when the release parameter is true, and only with a change ticket.
        stage('Promote to PROD?') {
            // Agent none means the approval wait does not hold a build executor.
            agent none
            when {
                allOf {
                    branch 'main'
                    expression { return params.PROMOTE_TO_PROD }
                }
            }
            steps {
                script {
                    if (!params.CHANGE_TICKET?.trim()) {
                        error 'CHANGE_TICKET is required before production promotion.'
                    }
                    timeout(time: 4, unit: 'HOURS') {
                        def approval = input(
                            message: "Approve production deployment of ${env.IMAGE_DIGEST_REF} for change ${params.CHANGE_TICKET}?",
                            ok: 'Approve production deployment',
                            submitter: 'REPLACE_ME_PROD_APPROVER_GROUP',
                            submitterParameter: 'APPROVED_BY',
                            parameters: [
                                booleanParam(
                                    name: 'EVIDENCE_REVIEWED',
                                    defaultValue: false,
                                    description: 'I reviewed the test, scan, SBOM, digest, ZAP, and rollback evidence.'
                                )
                            ]
                        )
                        if (!approval.EVIDENCE_REVIEWED) {
                            error 'The approver must confirm that the evidence was reviewed.'
                        }
                        env.APPROVED_BY = approval.APPROVED_BY
                        echo "Production approved by ${env.APPROVED_BY} for change ${params.CHANGE_TICKET}"
                    }
                }
            }
        }

        // Stage 12 in the course order.
        // Enterprise rule: kube-bench itself runs in a scheduled compliance job
        // with node access. This application pipeline checks fresh signed
        // evidence instead of running privileged node checks from a build agent.
        stage('K8S CIS Benchmark') {
            when {
                allOf {
                    branch 'main'
                    expression { return params.PROMOTE_TO_PROD }
                }
            }
            parallel {
                stage('CIS Master Evidence') {
                    steps {
                        sh 'bash cis-evidence-check.sh master reports/cis-master.json'
                    }
                }
                stage('CIS Etcd Evidence') {
                    steps {
                        sh 'bash cis-evidence-check.sh etcd reports/cis-etcd.json'
                    }
                }
                stage('CIS Kubelet Evidence') {
                    steps {
                        sh 'bash cis-evidence-check.sh kubelet reports/cis-kubelet.json'
                    }
                }
            }
        }

        // Stage 13 in the course order.
        // PROD receives the same digest that passed DEV. The image is not rebuilt.
        stage('K8S Deployment - PROD') {
            when {
                allOf {
                    branch 'main'
                    expression { return params.PROMOTE_TO_PROD }
                }
            }
            steps {
                writeFile(
                    file: 'provenance/production-approval.txt',
                    text: "changeTicket=${params.CHANGE_TICKET}\napprovedBy=${env.APPROVED_BY}\nimage=${env.IMAGE_DIGEST_REF}\n"
                )
                withCredentials([file(credentialsId: 'kubeconfig-prod', variable: 'KUBECONFIG_FILE')]) {
                    sh """
                        set -eu
                        export KUBECONFIG="\${KUBECONFIG_FILE}"
                        helm upgrade --install ${env.APP_NAME} ${env.HELM_CHART_PATH} \
                          --namespace ${env.PROD_NAMESPACE} \
                          --values ${env.PROD_VALUES_FILE} \
                          --set image.repository=${env.IMAGE_REPOSITORY} \
                          --set image.tag=${env.IMAGE_TAG} \
                          --set image.digest=${env.IMAGE_DIGEST} \
                          --atomic \
                          --wait \
                          --timeout 10m
                        kubectl rollout status deployment/${env.DEPLOYMENT_NAME} \
                          --namespace ${env.PROD_NAMESPACE} \
                          --timeout=10m
                        kubectl get pods,service \
                          --namespace ${env.PROD_NAMESPACE}
                    """
                }
            }
        }

        // Stage 14 in the course order.
        stage('Integration Tests - PROD') {
            when {
                allOf {
                    branch 'main'
                    expression { return params.PROMOTE_TO_PROD }
                }
            }
            steps {
                script {
                    try {
                        withEnv(["APPLICATION_URL=${env.PROD_APPLICATION_URL}"]) {
                            sh 'bash integration-test-PROD.sh'
                        }
                    } catch (err) {
                        echo 'PROD integration tests failed, so the PROD deployment will be rolled back.'
                        withCredentials([file(credentialsId: 'kubeconfig-prod', variable: 'KUBECONFIG_FILE')]) {
                            sh """
                                export KUBECONFIG="\${KUBECONFIG_FILE}"
                                kubectl rollout undo deployment/${env.DEPLOYMENT_NAME} \
                                  --namespace ${env.PROD_NAMESPACE}
                                kubectl rollout status deployment/${env.DEPLOYMENT_NAME} \
                                  --namespace ${env.PROD_NAMESPACE} \
                                  --timeout=10m
                            """
                        }
                        throw err
                    }
                }
            }
        }
    }

    post {
        always {
            // Publish reports even when a gate fails, because the failure
            // evidence is exactly what the engineer needs for the fix.
            junit allowEmptyResults: true, testResults: 'target/surefire-reports/*.xml'
            script {
                // A missing report after an early failure must not hide the
                // original failed stage, so publisher errors are logged here
                // and the evidence checklist verifies the final report pack.
                try { jacoco execPattern: 'target/jacoco.exec' }
                catch (err) { echo "JaCoCo report was not published: ${err}" }
                try { pitmutation mutationStatsFile: '**/target/pit-reports/**/mutations.xml' }
                catch (err) { echo "PIT report was not published: ${err}" }
                try { dependencyCheckPublisher pattern: 'target/dependency-check-report.xml' }
                catch (err) { echo "Dependency-Check report was not published: ${err}" }
            }

            // Archive the evidence pack with fingerprints, so the exact files
            // from this build can be identified during audit or incident review.
            archiveArtifacts(
                artifacts: 'reports/**,sbom/**,provenance/**,target/*.jar',
                allowEmptyArchive: true,
                fingerprint: true
            )
        }
        success {
            script {
                env.failedStage = 'none'
                env.emoji = ':white_check_mark: :tada: :thumbsup_all:'
                sendNotification('SUCCESS')
            }
        }
        failure {
            script {
                env.failedStage = getFailedStages(currentBuild)
                env.emoji = ':x: :red_circle: :sos:'
                sendNotification('FAILURE')
            }
        }
        unstable {
            script {
                env.failedStage = getFailedStages(currentBuild)
                env.emoji = ':warning:'
                sendNotification('UNSTABLE')
            }
        }
        aborted {
            script {
                env.failedStage = getFailedStages(currentBuild)
                env.emoji = ':octagonal_sign:'
                sendNotification('ABORTED')
            }
        }
        cleanup {
            cleanWs(deleteDirs: true, notFailBuild: true)
        }
    }
}
