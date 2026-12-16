pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
    }

    environment {
        DEPLOY_DIR = 'recruitly'
        PATH = "/opt/sonar-scanner/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Backend - Test & Package') {
            steps {
                dir('backend') {
                    sh 'chmod +x mvnw'
                    sh './mvnw -B -DskipTests=false test'
                    sh './mvnw -B -DskipTests package'
                }
            }
        }

        stage('Frontend - Lint & Build') {
            steps {
                dir('frontend') {
                    sh 'npm ci'
                    sh 'npm run lint'
                    sh 'npm run build'
                }
            }
        }

        stage('SonarQube Analysis') {
            steps {
                withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                    sh '''
                        sonar-scanner \
                          -Dsonar.host.url="$SONAR_HOST_URL" \
                          -Dsonar.token="$SONAR_TOKEN" \
                          -Dsonar.projectKey=recruitly \
                          -Dsonar.projectName=Recruitly \
                          -Dsonar.sources=backend/src/main/java,frontend/src \
                          -Dsonar.tests=backend/src/test/java \
                          -Dsonar.java.binaries=backend/target/classes \
                          -Dsonar.sourceEncoding=UTF-8
                    '''
                }
            }
        }

        stage('Deploy (Docker host)') {
            when {
                anyOf {
                    branch 'main'
                    branch 'jenkins-ci/cd'
                }
            }
            steps {
                sshagent(credentials: ['docker-host-ssh']) {
                    sh '''
                        mkdir -p ~/.ssh
                        ssh-keyscan -H "$DOCKER_HOST" >> ~/.ssh/known_hosts 2>/dev/null
                        REMOTE_USER="jenkins-deploy"
                        REMOTE_DIR="/home/$REMOTE_USER/$DEPLOY_DIR"
                        tar \
                          --exclude='.git' \
                          --exclude='.notes' \
                          --exclude='backend/.env' \
                          --exclude='backend/node_modules' \
                          --exclude='backend/target' \
                          --exclude='frontend/node_modules' \
                          --exclude='frontend/dist' \
                          --exclude='*.db' \
                          --exclude='*.log' \
                          -czf - . | ssh "$REMOTE_USER@$DOCKER_HOST" \
                            "mkdir -p '$REMOTE_DIR' && tar -xzf - -C '$REMOTE_DIR'"
                        ssh "$REMOTE_USER@$DOCKER_HOST" \
                          "cd '$REMOTE_DIR' && FRONTEND_PORT=80 docker compose up -d --build && docker compose ps"
                    '''
                }
            }
        }
    }

    post {
        always {
            cleanWs()
        }
    }
}
