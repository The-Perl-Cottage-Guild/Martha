# Martha design philosophy

Martha helps programmers turn wxPerl source into Windows applications they can
test, distribute, and maintain. The programmer should be able to understand what
Martha did, correct it, and carry the work to another installation.

## Respect for the worker

Leo XIII's [*Rerum Novarum*][rn] (§§20, 42, 44) affirms the dignity of the
worker and the personal character of work. Leo XIV's [*Magnifica Humanitas*][mh]
(§§68–71, 148–156) discusses subsidiarity and asks that technology support
people at work, preserving their initiative and judgment. For Martha, this
means saving the programmer's time, keeping real choices in their hands, and
taking care of the source and settings they have already invested effort in.

In Luke 10:38–42, the biblical Martha welcomes Christ into her home and attends
to the work of hospitality. Her concern that help be available is a fitting
reminder to make practical assistance easy to find. Christ's reply also invites
discernment about which tasks deserve our attention. In this project that means
giving the programmer a clear path through the work and letting each control
earn its place. [Luke 10:38–42 (Douay–Rheims)][luke]

## Martha in the Perl Lazarus Project

[*The Perl Craftsman Returns to the Windows Desktop*][craftsman] describes
completed work from the customer's point of view. For Martha, a successful
build is a step toward an application that installs, runs, upgrades, and can
be removed on the customer's Windows system. The installer should use the
privileges it needs and preserve user-created data.

[*The Perl Lazarus Workshop*][workshop] places Martha at the packaging end of
an existing toolchain. A developer should be able to reproduce a build
outside the GUI using the selected Perl, emitted command, and generated
files. Give credit to the maintainers whose work makes this possible and
honor the licenses of the tools Martha distributes.

[*Raising a Working wxPerl Shop on Windows*][raising] teaches by following a
complete, repeatable example. Keep the build log and environment details
available and give newcomers a small project with a visible result. Record
which native Windows configurations were tested and where qualification is
still needed.

## Apply this to the software

- **Make the ordinary path clear.** Show the active Perl and the next action.
  Let the programmer test source, build and test the EXE, then make a ZIP or
  installer. Put the controls for a task beside its output. Use readable
  labels, keyboard navigation, and Windows display and accessibility settings.
  Enable controls when their requirements are met. Preserve disabled settings
  and provide an understandable next step without unnecessary interruptions.
- **Handle routine work and explain consequential choices.** Detect the tools
  and DLLs associated with the selected Perl. Show the modules a bundle
  requires. Keep those modules checked while required, explain the lock next
  to the controls, and restore independent choices when the bundle is removed.
- **Protect the work already done.** Honor Save, Discard, and Cancel. Ask
  before replacing an edited Makefile or Inno Setup script. Preserve the last
  successful EXE through a failed build and identify when it is stale.
- **Give a practical way to recover.** Say what failed, which environment was
  affected, and what the programmer can do next. Keep a single copyable
  dependency-install log with a stop control. Keep complete diagnostics,
  generated scripts, and manual overrides available for diagnosis.
- **Make projects transferable.** Resolve project files relative to the
  project. Keep tool locations and preferences local. Show what needs
  attention when a project moves, and preserve the installer identity used
  for upgrades.
- **Verify the work on Windows.** Install the actual distribution into a fresh
  supported Strawberry Perl with wxPerl. Build a real application, verify its
  resources after relocation and its TLS certificate checks, and exercise
  upgrade and uninstall. Keep examples and instructions usable by someone
  who is learning the workflow.

In review, check that the change solves a concrete problem, preserves the
programmer's choices and work, and uses an existing control or workflow where
that already serves the purpose.

[rn]: https://www.vatican.va/content/leo-xiii/en/encyclicals/documents/hf_l-xiii_enc_15051891_rerum-novarum.html
[mh]: https://www.vatican.va/content/leo-xiv/en/encyclicals/documents/20260515-magnifica-humanitas.html
[luke]: https://drbo.org/cgi-bin/d?b=drb&bk=49&ch=10&l=38-42#x
[craftsman]: https://wiki.perl-guilds.net/index.php?title=The_Perl_Craftsman_Returns_to_the_Windows_Desktop
[workshop]: https://wiki.perl-guilds.net/index.php?title=The_Perl_Lazarus_Workshop
[raising]: https://wiki.perl-guilds.net/index.php?title=Raising_a_Working_wxPerl_Shop_on_Windows
