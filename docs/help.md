---
description: Answers to common problems with Picassio, and where to report a bug or a security problem.
---

# Help

## Common problems

??? question "macOS says it can't check Picassio, or won't open it"

    Picassio isn't notarized by Apple, which needs a paid developer account. [Allow it once in System Settings](install.md#open-it-the-first-time), or [build it yourself](develop.md).

??? question "I only see the photo I opened, not the rest of the folder"

    macOS is keeping Picassio out of that folder. Open **System Settings > Privacy & Security > Files & Folders**, turn the folder on under Picassio, then open the photo again.

    If you opened several photos at once, Picassio shows just those. Open one photo to see its whole folder.

??? question "A photo won't open"

    Check that it opens in Preview. If it doesn't, the file is damaged or macOS doesn't know its format. If it does, [report it](https://github.com/JayPrIO/picassio-app/issues/new/choose) with the format and camera model.

??? question "Save asks me for a new file"

    Picassio never replaces [some kinds of files](formats.md), such as RAW and WebP. It also asks when a photo is locked or read-only.

??? question "Can I get the original back after saving?"

    Not from Picassio, because Save keeps no backup. If you use Time Machine, look there. To keep both next time, use **Save As**.

??? question "Does Picassio send my photos anywhere?"

    No. It has no code that connects to the internet, and you can check that in the [source](https://github.com/JayPrIO/picassio-app/tree/master/Sources).

??? question "Is this Google's Picasa?"

    No. It's a new app inspired by Picasa's viewer. It isn't connected to or endorsed by Google, and it doesn't have Picasa's albums, face tags or syncing.

## Get in touch

<div class="grid cards" markdown>

-   :lucide-bug: **Something's wrong**

    Tell us what happened and how to make it happen again.

    [Report a problem →](https://github.com/JayPrIO/picassio-app/issues/new?template=bug_report.yml)

-   :lucide-lightbulb: **You have an idea**

    Say what you're trying to do, and how you do it today.

    [Suggest a feature →](https://github.com/JayPrIO/picassio-app/issues/new?template=feature_request.yml)

-   :lucide-shield-alert: **It's a security problem**

    Please report it privately instead of opening a public issue.

    [How to report it →](https://github.com/JayPrIO/picassio-app/security/policy)

-   :lucide-git-pull-request: **You want to help**

    Bug reports, fixes, tests and better docs are all welcome.

    [Contribute →](https://github.com/JayPrIO/picassio-app/blob/master/CONTRIBUTING.md)

</div>
