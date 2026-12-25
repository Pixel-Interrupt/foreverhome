# Security

## Reporting a problem

Please report security problems privately, not in a public issue:

- through GitHub's private vulnerability reporting (this repository's **Security** tab, then
  **Report a vulnerability**), or
- by email to release@pixelinterrupt.nz.

Say what you found, how to reproduce it, and which release you tried it on. We aim to reply
within a week. Please give us a fair chance to fix it before you tell anyone else.

## What is supported

Only the latest release is supported. Fixes go into the next release, so please check that a
problem is still there in the latest one.

## What to be careful with

- **World files from strangers.** The game can import a world file (Menu, then Import world). A world
  file is data the game reads and writes back into its own storage, so only import files from
  people you trust. Anything a crafted file can do beyond replacing your world is a bug we want
  to hear about.
- **The APK.** It asks for no Android permissions, not even the internet, so it can't open a
  network connection. Install only the APK from this repository's releases, and check it as the
  README's "Check it yourself" describes. Every official release is signed with the same key.
