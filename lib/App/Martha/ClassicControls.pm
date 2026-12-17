package App::Martha::ClassicControls;
use strict;
use warnings;

# Opt out of visual styles for the current process before creating HWNDs.
# Disabling per-control themes on bitmap buttons is insufficient: wxMSW
# owner-drawn buttons also consult IsAppThemed. Keep native widgets and
# their accessibility, default-button, focus and keyboard behaviour.
sub enable {
    return 1 unless $^O eq 'MSWin32';
    my $ok = eval {
        require Win32::API;
        my $set = Win32::API->new('uxtheme', 'SetThemeAppProperties', 'I', 'V')
            or die "SetThemeAppProperties unavailable: $^E";
        $set->Call(0);
        die "Windows did not disable visual styles for Martha" if theme_flags() != 0;
        1;
    };
    warn "Martha: classic controls unavailable; using native defaults: $@\n" unless $ok;
    return !!$ok;
}

sub theme_flags {
    return unless $^O eq 'MSWin32';
    require Win32::API;
    my $get = Win32::API->new('uxtheme', 'GetThemeAppProperties', '', 'I')
        or die "GetThemeAppProperties unavailable: $^E";
    return $get->Call();
}
1;
