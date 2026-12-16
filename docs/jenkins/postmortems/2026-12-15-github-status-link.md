# Postmortem: Jenkins GitHub status link used a placeholder URL

**Date:** 2026-12-15  
**Status:** Resolved

## Summary

GitHub's Jenkins commit-status **Details** link pointed to
`unconfigured-jenkins-location`, although the build completed successfully and
the GitHub webhook and build logs were working. The failure was limited to the
URL attached to the status; it did not affect the build or deployment.

## Impact

The Details link for the affected status did not open the Jenkins build. GitHub
kept displaying the incorrect URL on that already-posted status.

## Cause

Jenkins uses its configured Jenkins URL as the base address when generating
commit-status links. The `JenkinsLocationConfiguration.xml` file was missing,
so the URL had not been persisted. The configuration form displayed the
intended value, but saving the form had not taken effect.

## Resolution

The Jenkins URL was set directly through the Jenkins Script Console to the
instance's reachable base URL, which persisted the location configuration.
A subsequent commit triggered a build, and its GitHub status linked to the
correct Jenkins address.

Previously posted statuses were not rewritten; the affected build's status
continued to show its original placeholder URL.

## Follow-up

- When a commit-status Details link is wrong, verify the Jenkins URL in
  **Manage Jenkins → System → Jenkins Location** and confirm that the setting
  was actually saved.
- Verify the URL on a newly posted GitHub status after the fix. Existing
  statuses retain the target URL they were originally given.
- A successful build and webhook delivery do not by themselves confirm that
  the status link is correct.
