# Martha extended wxPerl applications

Eight standalone examples written directly in Perl and wxPerl. Each directory
contains its own entry script and acceptance guide. The separate Wx-Demo-0.22
directory is the unmodified upstream CPAN release, with its own licensing and
documentation. It includes modules and resources (including XRC demonstrations).

The eight original examples are distributed under the same terms as Martha.
The original scripts execute their model checks via --self-test without Wx
and --smoke-test under an actual desktop. For packaging, import each directory
into Martha, choose its entry, and use Package App. Compare the source,
packaged EXE, extracted portable ZIP and installed EXE. Sample data is
fictional or synthetic. Use trusted writable test directories.

Wx::Demo upstream source:
https://cpan.metacpan.org/authors/id/M/MD/MDOOTSON/Wx-Demo-0.22.tar.gz
SHA256: f61f7542b2f3cd819d82953606e375b9e8e62dc9ae4703500ffaf4d78b5b7af4
Entry: bin/wxperl_demo.pl. From the upstream directory use
perl -Ilib bin/wxperl_demo.pl --list to establish the runtime-specific
baseline. Compare the demo names and exercise source display, resources,
dialogs, and controls after packaging. Optional Wx modules depend on the
installed wxPerl distribution.

