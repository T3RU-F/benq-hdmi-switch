use strict;
use warnings;
my ($dir, $out) = @ARGV;
my @codes = qw(icp4 ic11 icp5 ic12 ic07 ic13 ic08 ic14 ic09 ic10);
my $payload = "";
for my $pt (16,32,128,256,512) {
    for my $suffix ("", '@2x') {
        my $file = "$dir/icon_${pt}x${pt}${suffix}.png";
        open my $handle, "<:raw", $file or die $!;
        local $/;
        my $png = <$handle>;
        die $file unless substr($png,1,3) eq "PNG";
        my ($w,$h) = unpack('NN',substr($png,16,8));
        die $file unless $w == $h && $w == $pt * ($suffix ? 2 : 1);
        $payload .= pack("a4N",shift(@codes),8+length($png)).$png;
    }
}
open my $file, ">:raw", $out or die $!;
print $file pack("a4N","icns",8+length($payload)).$payload;
