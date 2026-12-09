use strict; use warnings; use utf8;
binmode(STDOUT,":utf8"); binmode(STDIN,":utf8");
open(my $sf, "<:utf8", $ARGV[1]) or die; local $/; my $subject = <$sf>; close $sf;
open(my $tf, "<:utf8", $ARGV[0]) or die; my @toks = split /\n/, <$tf>; close $tf;
for my $t (@toks) {
  next unless $t =~ m{^s/(.*)/(.*)/([gism]*)$}s;
  my ($p,$r,$f) = ($1,$2,$3);
  my $x = $subject;
  my $code = "\$x =~ s/\\Q\0\\E/\0/$f;";
  # build via eval with interpolated raw pattern
  my $ok = eval { my $e = "\$x =~ s/$p/$r/$f;"; eval $e; die $@ if $@; 1 };
  next unless $ok;
  $x =~ s/\n/\\n/g;
  print "$t\t$x\n";
}
