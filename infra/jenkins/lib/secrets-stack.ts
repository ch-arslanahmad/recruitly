import { Stack, StackProps, Tags } from "aws-cdk-lib/core";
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
      secretName: "github-token",
      description: "GitHub token used by Jenkins",
    });
    Tags.of(this.githubToken).add("jenkins:credentials:type", "string");

    this.sonarToken = new secretsmanager.Secret(this, "SonarToken", {
      secretName: "sonar-token",
      description: "SonarQube token used by Jenkins",
    });
    Tags.of(this.sonarToken).add("jenkins:credentials:type", "string");

    this.dockerHostSsh = new secretsmanager.Secret(this, "DockerHostSsh", {
      secretName: "docker-host-ssh",
      description: "SSH private key Jenkins uses to access the Docker host",
    });
    Tags.of(this.dockerHostSsh).add(
      "jenkins:credentials:type",
      "sshUserPrivateKey",
    );
    Tags.of(this.dockerHostSsh).add(
      "jenkins:credentials:username",
      "jenkins-deploy",
    );

    this.jenkinsAdminPassword = new secretsmanager.Secret(
      this,
      "JenkinsAdminPassword",
      {
        secretName: "jenkins-admin-password",
        description: "Password for the Jenkins administrator account",
      },
    );
  }
}
