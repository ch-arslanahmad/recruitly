#!/usr/bin/env node
import * as cdk from 'aws-cdk-lib/core';
import { JenkinsStack } from '../lib/jenkins-stack';

const app = new cdk.App();
new JenkinsStack(app, 'JenkinsStack');
