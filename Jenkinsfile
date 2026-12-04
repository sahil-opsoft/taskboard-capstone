// Jenkinsfile: the capstone CI/CD pipeline (Multibranch Pipeline job).
//
// Every branch and pull request runs:  checkout -> build+test -> SonarQube gate ->
// docker build -> Trivy -> push to ECR.   Only "main" also deploys to k3s.
// Any failing stage stops the pipeline, so a bad change never reaches the cluster.
//
// No secrets in this file. AWS access comes from the EC2 instance role; the SonarQube
// token and the app secret come from the Jenkins credential store.

pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()                       // one build per branch at a time
        timeout(time: 45, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }

    environment {
        AWS_REGION = 'ap-southeast-2'
        IMAGE_NAME = 'taskboard'
        K8S_NS     = 'taskboard'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.GIT_SHORT = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
                    // Registry address is derived from the instance role's account: nothing hard-coded.
                    env.AWS_ACCOUNT  = sh(script: 'aws sts get-caller-identity --query Account --output text', returnStdout: true).trim()
                    env.ECR_REGISTRY = "${env.AWS_ACCOUNT}.dkr.ecr.${env.AWS_REGION}.amazonaws.com"
                    env.IMAGE        = "${env.ECR_REGISTRY}/${env.IMAGE_NAME}:${env.GIT_SHORT}"
                    currentBuild.description = "${env.GIT_SHORT}"
                }
                echo "Branch ${env.BRANCH_NAME}, commit ${env.GIT_SHORT}, image ${env.IMAGE}"
            }
        }

        stage('Maven build and test') {
            steps {
                // verify = compile + unit tests + JaCoCo coverage report + package the jar
                sh 'mvn -B clean verify'
            }
            post {
                always {
                    junit 'target/surefire-reports/*.xml'
                    archiveArtifacts artifacts: 'target/*.jar', fingerprint: true
                }
            }
        }

        // SonarQube Community keeps ONE analysis history per project. Two branches analysed at
        // the same moment collide ("Date of analysis cannot be older than the last known
        // analysis"), so only one build at a time may run these two stages.
        stage('Code quality') {
            options { lock('sonarqube-taskboard') }
            stages {
                stage('SonarQube analysis') {
                    steps {
                        // "sonarqube" is the server configured by JCasC (URL + token).
                        withSonarQubeEnv('sonarqube') {
                            sh 'mvn -B org.sonarsource.scanner.maven:sonar-maven-plugin:sonar -Dsonar.projectKey=taskboard -Dsonar.projectName=taskboard'
                        }
                    }
                }

                stage('Quality gate') {
                    steps {
                        // Waits for SonarQube's webhook; a failed gate aborts the pipeline here,
                        // BEFORE any image is built or pushed.
                        timeout(time: 10, unit: 'MINUTES') {
                            waitForQualityGate abortPipeline: true
                        }
                    }
                }
            }
        }

        stage('Docker build') {
            steps {
                sh 'docker build --build-arg APP_VERSION=${GIT_SHORT} -t ${IMAGE} .'
            }
        }

        stage('Trivy scan') {
            // Trivy keeps its vulnerability DB in one cache folder and locks it while in use.
            // Parallel branch builds would time out waiting ("cache may be in use by another
            // process"), so builds take turns on this stage.
            options { lock('trivy-cache') }
            steps {
                // Full HIGH+CRITICAL report kept as a build artifact (does not fail the build).
                sh 'trivy image --quiet --scanners vuln --timeout 15m --severity HIGH,CRITICAL --ignore-unfixed --output trivy-image-report.txt ${IMAGE}'
                // The gate: fail on any CRITICAL finding that has a fix (accepted ones are in .trivyignore).
                sh 'trivy image --quiet --scanners vuln --timeout 15m --severity CRITICAL --ignore-unfixed --exit-code 1 ${IMAGE}'
                // Misconfiguration scan of the Dockerfile and Kubernetes manifests
                // (Terraform and Ansible are reviewed through pull requests, not this gate).
                sh 'trivy config --quiet --severity CRITICAL --exit-code 1 --skip-dirs terraform --skip-dirs ansible .'
            }
            post {
                always {
                    archiveArtifacts artifacts: 'trivy-image-report.txt', allowEmptyArchive: true
                }
            }
        }

        stage('Push to ECR') {
            steps {
                // Login with the instance role (token valid 12 h). Tags are IMMUTABLE in ECR,
                // so a re-run of the same commit skips the push instead of failing.
                sh '''
                    aws ecr get-login-password --region ${AWS_REGION} | docker login --username AWS --password-stdin ${ECR_REGISTRY}
                    if aws ecr describe-images --region ${AWS_REGION} --repository-name ${IMAGE_NAME} --image-ids imageTag=${GIT_SHORT} >/dev/null 2>&1; then
                        echo "Tag ${GIT_SHORT} already in ECR, not pushing again"
                    else
                        docker push ${IMAGE}
                    fi
                '''
            }
        }

        stage('Deploy to k3s') {
            when { branch 'main' }   // feature branches and PRs stop after the push
            steps {
                withCredentials([string(credentialsId: 'taskboard-app-secret', variable: 'APP_SECRET_TOKEN')]) {
                    sh '''
                        kubectl apply -f k8s/namespace.yaml

                        # Pull secret for ECR, refreshed on every deploy because ECR tokens expire after 12 h.
                        kubectl -n ${K8S_NS} create secret docker-registry ecr-pull \
                          --docker-server=${ECR_REGISTRY} --docker-username=AWS \
                          --docker-password="$(aws ecr get-login-password --region ${AWS_REGION})" \
                          --dry-run=client -o yaml | kubectl apply -f -

                        # App Secret from the Jenkins credential store; never written to the repo.
                        kubectl -n ${K8S_NS} create secret generic taskboard-secret \
                          --from-literal=APP_SECRET_TOKEN="${APP_SECRET_TOKEN}" \
                          --dry-run=client -o yaml | kubectl apply -f -

                        # Fill in this build's version and image, then apply everything.
                        sed "s#__APP_VERSION__#${GIT_SHORT}#" k8s/configmap.yaml | kubectl apply -f -
                        kubectl apply -f k8s/service.yaml -f k8s/ingress.yaml
                        sed -e "s#__IMAGE__#${IMAGE}#" -e "s#__APP_VERSION__#${GIT_SHORT}#" k8s/deployment.yaml | kubectl apply -f -

                        # Wait for the rolling update. If it does not finish, roll back and fail the build.
                        if ! kubectl -n ${K8S_NS} rollout status deployment/taskboard --timeout=240s; then
                            echo "Rollout failed, rolling back to the previous version"
                            kubectl -n ${K8S_NS} rollout undo deployment/taskboard
                            exit 1
                        fi
                    '''
                }
            }
        }

        stage('Smoke test') {
            when { branch 'main' }
            steps {
                // Through Traefik, the same way a user reaches the app.
                sh '''
                    curl -sf --retry 5 --retry-delay 3 http://localhost/api/info | tee smoke.json
                    grep -q "\\"version\\":\\"${GIT_SHORT}\\"" smoke.json
                '''
            }
        }
    }

    post {
        always {
            // Keep the disk tidy: remove this build's local image (it is in ECR now).
            sh 'docker rmi ${IMAGE} >/dev/null 2>&1 || true'
        }
    }
}
