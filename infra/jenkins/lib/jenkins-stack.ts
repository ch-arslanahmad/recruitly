import { CfnOutput, Duration, Stack, StackProps } from "aws-cdk-lib/core";
import { Construct } from "constructs";
import * as ec2 from "aws-cdk-lib/aws-ec2";
import * as secretsmanager from "aws-cdk-lib/aws-secretsmanager";

interface JenkinsStackProps extends StackProps {
  secrets: {
    githubToken: secretsmanager.ISecret;
    sonarToken: secretsmanager.ISecret;
    dockerHostSsh: secretsmanager.ISecret;
    jenkinsAdminPassword: secretsmanager.ISecret;
  };
}

export class JenkinsStack extends Stack {
  constructor(scope: Construct, id: string, props: JenkinsStackProps) {
    super(scope, id, props);

    // using default VPC for Jenkins stack, you can also create a new VPC if needed
    const vpc = ec2.Vpc.fromLookup(this, "DefaultVpc", {
      isDefault: true,
    });

    // === Security Groups ===

    const jenkinsSg = new ec2.SecurityGroup(this, "JenkinsSecurityGroup", {
      vpc,
      description: "Security group for Jenkins",
      allowAllOutbound: true,
    });

    // port 22 and 8080 allowed to access from outside (jenkins)
    jenkinsSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(22), "SSH"); // formal word for inbound is ingress
    jenkinsSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(8080), "Jenkins"); // inbound rule

    const sonarSg = new ec2.SecurityGroup(this, "SonarQubeSecurityGroup", {
      vpc,
      description: "Security group for SonarQube",
      allowAllOutbound: true,
    });

    // port 22 and 9000 allowed to access from outside (sonarqube)
    sonarSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(22), "SSH");
    sonarSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(9000), "SonarQube");

    const dockerSg = new ec2.SecurityGroup(this, "DockerSecurityGroup", {
      vpc,
      description: "Security group for Docker deployment host",
      allowAllOutbound: true,
    });

    // port 22 and 80 allowed to access from outside (docker)
    dockerSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(22), "SSH");
    dockerSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(80), "HTTP");

    // keypair
    const keyPair = ec2.KeyPair.fromKeyPairName(
      this,
      "DevopsKeyPair",
      "devops-key",
    );

    // get ubuntu ISO
    const ubuntu2404 = ec2.MachineImage.lookup({
      name: "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*",
      owners: ["099720109477"],
    });

    const publicSubnets = { subnetType: ec2.SubnetType.PUBLIC };

    const jenkins = new ec2.Instance(this, "JenkinsInstance", {
      vpc,
      vpcSubnets: publicSubnets, // put instance in VPC's public subnets.
      instanceType: new ec2.InstanceType("t3.micro"),
      machineImage: ubuntu2404,
      securityGroup: jenkinsSg,
      keyPair,
      // / public IP to be assigned to this instance
      associatePublicIpAddress: true,
      // Configure the EBS disk used as the instance's root filesystem.
      blockDevices: [
        {
          deviceName: "/dev/sda1",
          // Create an 8-GiB disk. It survives stop/start, but is deleted on termination by default.
          volume: ec2.BlockDeviceVolume.ebs(8, {
            // Use the general-purpose SSD EBS volume type.
            volumeType: ec2.EbsDeviceVolumeType.GP3,
            // Encrypt the disk at rest.
            encrypted: true,
          }),
        },
      ],
    });

    // Let Jenkins read only the secrets it needs from Secrets Manager.
    props.secrets.githubToken.grantRead(jenkins.role);
    props.secrets.sonarToken.grantRead(jenkins.role);
    props.secrets.dockerHostSsh.grantRead(jenkins.role);
    props.secrets.jenkinsAdminPassword.grantRead(jenkins.role);

    const sonarqube = new ec2.Instance(this, "SonarQubeInstance", {
      vpc,
      vpcSubnets: publicSubnets,
      instanceType: new ec2.InstanceType("c7i-flex.large"), // 2 vCPU, 4 GiB RAM
      machineImage: ubuntu2404,
      securityGroup: sonarSg,
      keyPair,
      associatePublicIpAddress: true,
      blockDevices: [
        {
          deviceName: "/dev/sda1",
          // Create a 20-GiB disk.
          volume: ec2.BlockDeviceVolume.ebs(20, {
            volumeType: ec2.EbsDeviceVolumeType.GP3,
            encrypted: true,
          }),
        },
      ],
    });

    const dockerHost = new ec2.Instance(this, "DockerHostInstance", {
      vpc,
      vpcSubnets: publicSubnets,
      instanceType: new ec2.InstanceType("t3.micro"), // 2vCPU, 1GB RAM
      machineImage: ubuntu2404,
      securityGroup: dockerSg,
      keyPair,
      associatePublicIpAddress: true,
      blockDevices: [
        {
          deviceName: "/dev/sda1",
          volume: ec2.BlockDeviceVolume.ebs(8, {
            volumeType: ec2.EbsDeviceVolumeType.GP3,
            encrypted: true,
          }),
        },
      ],
    });

    // Outputs for public IPs and DNS names of the instances
    new CfnOutput(this, "JenkinsPublicIp", {
      value: jenkins.instancePublicIp,
    });

    new CfnOutput(this, "JenkinsPublicDns", {
      value: jenkins.instancePublicDnsName,
    });

    new CfnOutput(this, "SonarQubePublicIp", {
      value: sonarqube.instancePublicIp,
    });

    new CfnOutput(this, "DockerHostPublicIp", {
      value: dockerHost.instancePublicIp,
    });
  }
}
