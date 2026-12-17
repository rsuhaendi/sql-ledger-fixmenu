use strict;
use warnings;

use Test::More;
use lib '.';

use SL::Form;

my $form = bless {}, 'Form';

subtest 'mobile flag menang atas user agent' => sub {
    local $ENV{HTTP_USER_AGENT} = 'Mozilla/5.0 (X11; Linux x86_64) Chrome/120.0';
    $form->{sl_mobile} = 1;
    is($form->is_mobile, 1, 'sl_mobile=1 memaksa tampilan HP');

    $form->{sl_mobile} = 0;
    is($form->is_mobile, 0, 'sl_mobile=0 memaksa tampilan desktop');

    delete $form->{sl_mobile};
    $form->{mobile} = 1;
    is($form->is_mobile, 1, 'mobile=1 tetap didukung');

    $form->{mobile} = '08123456789';
    is($form->is_mobile, 0, 'nomor HP di field mobile tidak dianggap flag');
};

subtest 'deteksi dari user agent' => sub {
    delete $form->{mobile};
    delete $form->{sl_mobile};

    local $ENV{HTTP_USER_AGENT} =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) Mobile/15E148';
    is($form->is_mobile, 1, 'iPhone terdeteksi mobile');

    local $ENV{HTTP_USER_AGENT} =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Mobile Safari/537.36';
    is($form->is_mobile, 1, 'Android terdeteksi mobile');

    local $ENV{HTTP_USER_AGENT} =
      'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120.0 Safari/537.36';
    is($form->is_mobile, 0, 'desktop tidak terdeteksi mobile');
};

done_testing;
