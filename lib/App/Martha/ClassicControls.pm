package App::Martha::ClassicControls;
use strict;
use warnings;

# Keep native non-client window chrome while opting out of client-control
# visual styles for this process before creating HWNDs.
use constant STAP_ALLOW_NONCLIENT => 1;
use constant STAP_ALLOW_CONTROLS => 2;

sub desired_flags {
    my ($flags) = @_;
    return ($flags | STAP_ALLOW_NONCLIENT) & ~STAP_ALLOW_CONTROLS;
}
# Disabling per-control themes on bitmap buttons is insufficient: wxMSW
# owner-drawn buttons also consult IsAppThemed. Keep native widgets and
# their accessibility, default-button, focus and keyboard behaviour.
sub enable {
    return 1 unless $^O eq 'MSWin32';
    my $ok = eval {
        require Win32::API;
        my $set = Win32::API->new('uxtheme', 'SetThemeAppProperties', 'I', 'V')
            or die "SetThemeAppProperties unavailable: $^E";
        my $desired = desired_flags(theme_flags());
        $set->Call($desired);
        die "Windows did not preserve native window chrome and classic controls"
            if theme_flags() != $desired;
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
