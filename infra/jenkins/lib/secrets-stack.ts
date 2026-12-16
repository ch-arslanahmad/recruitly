import { Stack, StackProps } from "aws-cdk-lib/core";
import { Construct } from "constructs";
import * as secretsmanager from "aws-cdk-lib/aws-secretsmanager";

export class SecretsStack extends Stack {
  readonly githubToken: secretsmanager.Secret;
  readonly sonarToken: secretsmanager.Secret;
  readonly dockerHostSsh: secretsmanager.Secret;
  readonly jenkinsAdminPassword: secretsmanager.Secret;

  constructor(scope: Construct, id: string, props?: StackProps) {
    super(scope, id, props);

    // Secrets Manager generates an initial random value. One-time credential
    // setup must replace it with a GitHub token before main setup preflight.
    this.githubToken = new secretsmanager.Secret(this, "GitHubToken", {
      secretName: "recruitly/jenkins/github-token",
      description: "GitHub token used by Jenkins",
    });

    this.sonarToken = new secretsmanager.Secret(this, "SonarToken", {
      secretName: "recruitly/jenkins/sonar-token",
      description: "SonarQube token used by Jenkins",
    });

    this.dockerHostSsh = new secretsmanager.Secret(this, "DockerHostSsh", {
      secretName: "recruitly/jenkins/docker-host-ssh",
      description: "SSH private key Jenkins uses to access the Docker host",
    });

    this.jenkinsAdminPassword = new secretsmanager.Secret(
      this,
      "JenkinsAdminPassword",
      {
        secretName: "recruitly/jenkins/admin-password",
        description: "Password for the Jenkins administrator account",
      },
    );
  }
}
