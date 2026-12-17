use strict;
use warnings;

use Test::More;
use lib '.';

use SL::Form;

my $form = bless {}, 'Form';

my $cfg_us = { numberformat => '1,000.00', dateformat => 'mm-dd-yy' };
my $cfg_id = { numberformat => '1.000,00', dateformat => 'dd-mm-yyyy' };

subtest 'escape / unescape' => sub {
    is($form->escape('a b+c/d'), 'a%20b%2bc%2fd', 'escape non-word characters');
    is($form->unescape('a+b%20c'), 'a b c', 'unescape plus and %20');
    is($form->unescape('%41%42'), 'AB', 'unescape hex letters');
};

subtest 'quote / unquote' => sub {
    is($form->quote(q{a"b+c}), 'a&quot;b&#43;c', 'quote double quote and plus');
    is($form->unquote('a&quot;b'), 'a"b', 'unquote entity');
    is($form->quote(undef), undef, 'undef passes through');
};

subtest 'round_amount' => sub {
    is($form->round_amount(1.005, 2), 1.01, 'rounds half up');
    is($form->round_amount(2.344, 2), 2.34, 'rounds down');
    is($form->round_amount(-1.005, 2), -1.01, 'rounds negative away from zero');
    is($form->round_amount(10, 0), 10, 'zero places');
};

subtest 'format_amount' => sub {
    is($form->format_amount($cfg_us, 1234.567, 2, ''), '1,234.57', 'US thousands');
    is($form->format_amount($cfg_us, -1234.567, 2, ''), '-1,234.57', 'negative');
    is($form->format_amount($cfg_us, -1234.567, 2, '-'), '(1,234.57)', 'accounting dash');
    is($form->format_amount($cfg_us, -1234.567, 2, 'DRCR'), '1,234.57 DR', 'DR suffix');
    is($form->format_amount($cfg_us, 0, 2, '0'), '0.00', 'zero with places');
    is($form->format_amount($cfg_us, 0, 2, ''), '', 'zero is blank');
    is($form->format_amount($cfg_id, 1234.567, 2, ''), '1.234,57', 'Indonesian thousands');
};

subtest 'parse_amount' => sub {
    is($form->parse_amount($cfg_us, '1,234.56'), 1234.56, 'US format');
    is($form->parse_amount($cfg_id, '1.234,56'), 1234.56, 'Indonesian format');
    is($form->parse_amount({ numberformat => "1'000.00" }, "1'234.56"), 1234.56, 'apostrophe thousands');
    is($form->parse_amount($cfg_us, '1234.56'), 1234.56, 'plain number');
};

subtest 'format_date' => sub {
    is($form->format_date('dd/mm/yyyy', '2026-12-17'), '17/12/2026', 'ISO to dd/mm/yyyy');
    is($form->format_date('mm-dd-yy', '20261217'), '12-17-26', 'ISO compact to mm-dd-yy');
    is($form->format_date('dd.mm.yyyy', '17122026'), '17.12.2026', 'compact ddmmyyyy');
};

subtest 'datetonum' => sub {
    is($form->datetonum($cfg_us, '12-17-26'), 20261217, 'mm-dd-yy');
    is($form->datetonum($cfg_us, '2026-12-17'), 20261217, 'ISO with separators');
    is($form->datetonum($cfg_us, '20261217'), 20261217, 'ISO compact wins');
    is($form->datetonum($cfg_us, '121726'), 20261217, 'compact mmddyy');
    is($form->datetonum($cfg_us, '12/17/2026'), 20261217, 'slash separated');
};

subtest 'valid_date' => sub {
    ok($form->valid_date($cfg_us, '2028-02-29'), 'leap day in leap year');
    ok(!$form->valid_date($cfg_us, '2026-02-29'), 'leap day in non-leap year');
    ok(!$form->valid_date($cfg_us, '2026-13-01'), 'month out of range');
    ok($form->valid_date($cfg_us, ''), 'empty date is allowed');
};

subtest 'datediff / add_date' => sub {
    is($form->datediff($cfg_us, '12-17-26', '01-01-27'), 15, 'days between');
    is($form->add_date($cfg_us, '12-17-26', 15, 'day'), '01-01-2027', 'add days');
    is($form->add_date($cfg_us, '12-17-26', -17, 'day'), '11-30-2026', 'subtract days');
    is($form->add_date($cfg_us, '12-17-26', 1, 'month'), '01-17-2027', 'add month');
    is($form->add_date($cfg_us, '02-28-26', 1, 'year'), '02-28-2027', 'add year');
};

subtest 'pad' => sub {
    is($form->pad('abc', '-', 'left', 5), 'abc--', 'left');
    is($form->pad('abc', '-', 'right', 5), '--abc', 'right');
    is($form->pad('abc', '-', 'center', 5), '--abc', 'center');
};

subtest 'sort_columns / sort_order' => sub {
    my $s = bless { sort => 'name' }, 'Form';
    is_deeply([ $s->sort_columns('date', 'name') ], [ 'name', 'date' ], 'selected column first');
    is($s->sort_order([ 'name', 'date' ], {}), 'name ASC,date', 'ascending');
    is($s->sort_order([ 'name', 'date' ], {}), 'name DESC,date', 'toggles direction');
};

done_testing;
