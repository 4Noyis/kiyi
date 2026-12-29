# Release notes

The manual [release workflow](../.github/workflows/release.yml) runs `gh release create --generate-notes` for fresh builds. GitHub groups merged pull requests using [the release configuration](../.github/release.yml).

Give each pull request a clear title and choose one primary label where possible. Use `accessibility` for accessibility changes, `enhancement` for features and improvements, `bug` for fixes and `documentation` for guide changes. Unlabeled and unmatched pull requests fall under **Other changes**.

## Before publication

1. Set `PREVIOUS_TAG` to the previous stable tag and `CANDIDATE_SHA` to the proposed full commit SHA. Run `git log --oneline "$PREVIOUS_TAG..$CANDIDATE_SHA"`. Direct pushes can be missing from the generated list, even when they change what users see.
2. Preview the generated notes in GitHub without publishing. Check the comparison range, titles and labels. Prepare a short summary of user-visible changes, upgrade steps and known limitations, including changes made outside pull requests. See [the 1.5.4 notes](releases/1.5.4.md) for an example.
3. Get explicit owner approval for the release, tag, SHA and notes before dispatch. The workflow publishes immediately after its checks and approvals. It regenerates the notes and does not import your preview or local Markdown. If the public text needs manual additions at launch, pause and agree on a publication plan with the owner.

## Website changelog

Prepare the website entry separately using the reviewed summary, version, build and release link. Check the published notes and assets against the [distribution checklist](distribution.md) before enabling downloads. The app release does not deploy [kiyi.dev](https://kiyi.dev/). Merging website changes into its own default branch triggers deployment. Obtain owner approval before publishing the website changes.

See [GitHub’s release note configuration](https://docs.github.com/en/repositories/releasing-projects-on-github/automatically-generated-release-notes).
