#!/usr/bin/env perl
#=====================================================================
# Tagih otomatis paket internet SQL-Ledger (fork)
#
# Dipasang oleh scripts/install-cron.sh sebagai /etc/cron.d/sql-ledger-isp-invoice.
# Default: setiap hari pukul 23:00 WIB.
#   0 23 * * * root cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
#
# Opsi:
#   --login=admin@ledger   login/config yang dipakai (default admin@ledger)
#   --dry-run              hanya tampilkan yang akan ditagih
#   --from=YYYY-MM-DD      jangan buat siklus sebelum tanggal ini
#                          (default: isi config/billing-start)
#   --until=YYYY-MM-DD     batasi siklus yang dibuat sampai tanggal ini
#   --next               generate invoice for next month cycle
#   --ahead=N          generate invoice for N months ahead
#=====================================================================

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/..";

use DBI;
use SL::Form;
use SL::User;
use SL::IS;

my $root = "$FindBin::Bin/..";
chdir $root or die "Cannot chdir $root: $!\n";

my $login = 'admin@ledger';
my $login_explicit = 0;
my $dry_run = 0;
my $next_mode = 0;   # generate next month(s)
my $ahead_months = 0; # generate N months ahead
my $until = '';      # batas tanggal siklus (YYYY-MM-DD)
my $from = '';       # batas bawah siklus (YYYY-MM-DD)
for my $arg (@ARGV) {
  if ($arg =~ /^--login=(.*)$/) { $login = $1; $login_explicit = 1 }
  elsif ($arg eq '--dry-run') { $dry_run = 1 }
  elsif ($arg =~ /^--from=(\d{4}-\d{2}-\d{2})$/) { $from = $1 }
  elsif ($arg =~ /^--until=(\d{4}-\d{2}-\d{2})$/) { $until = $1 }
  elsif ($arg eq '--next') { $next_mode = 1 }
  elsif ($arg =~ /^--ahead=(\d+)/) { $ahead_months = $1 }
  else { die "Unknown option: $arg\n" }
}

# Batas bawah tagih: siklus sebelum tanggal ini tidak dibuat supaya
# saldo/remaining customer yang sudah aktual tidak berubah. Nilai diambil
# dari --from, atau config/billing-start (satu tanggal YYYY-MM-DD).
my $billing_start = $from;
if (!$billing_start && open(my $bf, '<', "$root/config/billing-start")) {
  while (my $line = <$bf>) {
    $line =~ s/#.*//;
    $line =~ s/^\s+|\s+$//g;
    next unless $line;
    $billing_start = $1 if $line =~ /^(\d{4}-\d{2}-\d{2})$/;
    last;
  }
  close $bf;
}
print "Batas tagih: $billing_start\n" if $billing_start;

our %myconfig;
my $conf = "$root/users/$login.conf";
if (! -f $conf && ! $login_explicit) {
  opendir(my $dh, "$root/users") or die "Cannot open $root/users: $!\n";
  my @cands = sort grep { /\.conf$/ && $_ ne 'root login.conf' } readdir($dh);
  closedir $dh;
  if (@cands == 1) {
    $login = $cands[0];
    $login =~ s/\.conf$//;
    $conf = "$root/users/$login.conf";
  } elsif (@cands > 1) {
    my @names = map { (my $n = $_) =~ s/\.conf$//; $n } @cands;
    die "Config not found: $conf\nBeberapa login tersedia: " . join(', ', @names) . "\nGunakan --login=USER\@DATASET\n";
  }
}
die "Config not found: $conf\nGunakan --login=USER\@DATASET (lihat users/*.conf)\n" unless -f $conf;
require $conf;

# Sama seperti login web: koneksi DB diambil dari members dan passwordnya
# disandikan dengan uuencode di sana.
my $user = new User "$root/users/members", $login;
die "Login $login tidak ditemukan di users/members\n" unless $user && $user->{dbconnect};
for my $key (qw(dbconnect dbdriver dbhost dbname dboptions dbport dbuser)) {
  $myconfig{$key} = $user->{$key} if defined $user->{$key} && $user->{$key} ne '';
}
$myconfig{dbpasswd} = unpack 'u', $user->{dbpasswd} if $user->{dbpasswd};

my $form = bless {
  action        => '',
  script        => 'is.pl',
  path          => 'bin/mozilla',
  login         => $login,
  db            => $myconfig{dbname},
  vc            => 'customer',
  type          => 'invoice',
  rowcount      => 1,
  dateformat    => $myconfig{dateformat},
  numberformat  => $myconfig{numberformat},
  precision     => $myconfig{precision} || 2,
  language_code => '',
}, 'Form';

# dbconnect (AutoCommit) menyimpan migrasi skema sebelum transaksi invoice
# dimulai dengan AutoCommit=0.
my $bootstrap = $form->dbconnect(\%myconfig);
$bootstrap->disconnect;

my $dbh = $form->dbconnect_noauto(\%myconfig);

# Akun Piutang / Kas default untuk invoice otomatis.
my ($ar_accno) = $dbh->selectrow_array(q|
  SELECT accno FROM chart
   WHERE link = 'AR' AND closed = '0'
   ORDER BY accno LIMIT 1|);
my ($paid_accno) = $dbh->selectrow_array(q|
  SELECT accno FROM chart
   WHERE link LIKE 'AR_paid%' AND closed = '0'
   ORDER BY accno LIMIT 1|);
die "Akun Piutang (AR) belum ada\n" unless $ar_accno;

my $due_limit = $until ? "date '$until'" : 'current_date';
my $due_query = q{
  WITH base AS (
    SELECT c.id AS customer_id, c.name, c.curr, c.employee_id, c.billing_type, c.taxincluded,
           c.terms,
           coalesce(c.billing_day, date_part('day', c.startdate)::int) AS billing_day,
           p.id AS part_id, p.description AS part_description, p.sellprice,
           (c.startdate
             + (CASE WHEN lower(coalesce(c.billing_type, '')) = 'prabayar'
                     THEN 0 ELSE 1 END || ' months')::interval)::date AS base_cycle,
           c.billing_resume, c.enddate
      FROM customer c
      JOIN parts p ON (p.id = c.package_part_id)
     WHERE c.startdate IS NOT NULL
       AND coalesce(c.isp_status, 'Aktif') != 'Suspend'
  ), due0 AS (
    -- Setelah reaktivasi, siklus sebelum awal bulan aktif kembali dilewati.
    SELECT b.*, GREATEST(b.base_cycle, COALESCE(b.billing_resume, b.base_cycle)) AS fc0
      FROM base b
  ), due AS (
    -- Siklus pertama harus aligned >= fc0 (snap-up): tanpa ini cycle
    -- pertama bisa mendahului base_cycle/resume (backfill sebulan
    -- sebelum langganan mulai bila hari tagih < hari startdate).
    SELECT d0.*,
           CASE WHEN billing_cycle_date(d0.fc0, 0, d0.billing_day) >= d0.fc0
                THEN billing_cycle_date(d0.fc0, 0, d0.billing_day)
                ELSE billing_cycle_date(d0.fc0, 1, d0.billing_day) END AS first_cycle
      FROM due0 d0
  ), cycles AS (
    SELECT d.*,
           billing_cycle_date(d.first_cycle, g.n, d.billing_day) AS cycle
      FROM due d
      CROSS JOIN LATERAL generate_series(
        0,
        GREATEST(0, (date_part('year', current_date)::int * 12
                   + date_part('month', current_date)::int)
                  - (date_part('year', d.first_cycle)::int * 12
                   + date_part('month', d.first_cycle)::int))
      ) AS g(n)
  )
  SELECT s.*, to_char(s.cycle, 'YYYY-MM-DD') AS cycle_iso,
         coalesce(lower(s.billing_type),'prabayar') AS billing_type_norm
    FROM cycles s
    LEFT JOIN LATERAL (
      SELECT a2.id
        FROM ar a2
       WHERE a2.customer_id = s.customer_id
         AND (a2.billing_cycle = s.cycle
              -- Invoice lama kadang tanpa billing_cycle; transdate = siklus
              -- tetap dianggap sudah ditagih supaya tidak dobel.
              OR (a2.billing_cycle IS NULL AND a2.invoice = true
                  AND a2.transdate = s.cycle))
       LIMIT 1
    ) a ON true
   WHERE s.cycle <= current_date
     AND (s.enddate IS NULL OR s.cycle <= s.enddate)
     AND (s.billing_resume IS NULL OR s.cycle >= s.billing_resume)
     AND a.id IS NULL
   ORDER BY s.customer_id, s.cycle};
$due_query =~ s/WHERE s\.cycle <= current_date/WHERE s.cycle <= LEAST(current_date, $due_limit)/;
if ($billing_start) {
  $due_query =~ s/(WHERE s\.cycle <= LEAST\(current_date, [^)]*\))/$1\n     AND s.cycle >= date '$billing_start'/;
}

my $sth = $dbh->prepare($due_query) || die $dbh->errstr;
$sth->execute || die $dbh->errstr;

my $tax_sth = $dbh->prepare(q|
  SELECT c.accno, t.rate, c.description
    FROM partstax pt
    JOIN chart c ON (c.id = pt.chart_id)
    LEFT JOIN tax t ON (t.chart_id = c.id)
   WHERE pt.parts_id = ?|) || die $dbh->errstr;

my $created = 0;
my $failed  = 0;

while (my $row = $sth->fetchrow_hashref) {
  my $cycle = $row->{cycle_iso};

  if ($dry_run) {
    print "DRY-RUN $row->{name} $cycle $row->{part_description}\n";
    next;
  }

  my $one = bless { %$form }, 'Form';

  # Data pelanggan dan paket
  $one->{customer_id}   = $row->{customer_id};
  $one->{customer}      = $row->{name};
  $one->{transdate}     = $cycle;
  $one->{terms}         = $row->{terms} || 0;
  $one->{duedate}       = $one->{terms}
    ? $one->add_date(\%myconfig, $cycle, $one->{terms}, 'days')
    : $cycle;
  $one->{billing_cycle} = $cycle;
  $one->{currency}      = $row->{curr} || 'IDR';
  $one->{exchangerate}  = 1;
  $one->{taxincluded}   = $row->{taxincluded} ? 1 : 0;

  $one->{AR}             = $ar_accno;
  $one->{AR_paid_1}      = $paid_accno || '';
  $one->{paidaccounts}   = 1;
  $one->{paid_1}         = 0;
  $one->{datepaid_1}     = '';
  $one->{paymentmethod_1}= '';

  # Salesperson pelanggan dipakai supaya komisi tetap teratribusi.
  $one->{employee} = '';
  if ($row->{employee_id}) {
    $one->{employee} = "$row->{name}--$row->{employee_id}";
  }
  my ($sales_name) = $row->{employee_id}
    ? $dbh->selectrow_array(q|SELECT name FROM employee WHERE id = | . $row->{employee_id} . q| LIMIT 1|)
    : ();
  if ($sales_name) {
    $one->{employee} = "$sales_name--$row->{employee_id}";
  } else {
    # Jangan diam-diam memakai user login sebagai salesperson.
    $one->{import_no_employee_default} = 1;
  }

  # Hitung periode untuk dicetak di invoice.
  my $prev_cycle = $cycle;
  $prev_cycle =~ s/^(\d{4})-(\d{2})-(\d{2})$/sprintf('%04d-%02d-%02d',$1,$2,$3)/e;
  my ($yy,$mm,$dd) = split /-/, $cycle;
  my $pmm = $mm - 1; my $pyy = $yy;
  if ($pmm < 1) { $pmm = 12; $pyy--; }
  my $prev_start = sprintf('%04d-%02d-%02d', $pyy, $pmm, $dd);
  my $prev_end = sprintf('%04d-%02d-%02d', $yy, $mm, $dd);
  # prev_end = day before cycle
  my ($ey,$em,$ed) = split /-/, $cycle;
  my $prev_end_obj = $prev_end; # rough; better use add_date
  # Use simple month math: end of previous period is cycle - 1 day
  my $cycle_start = $cycle;
  my $cycle_end_mm = $mm + 1; my $cycle_end_yy = $yy;
  if ($cycle_end_mm > 12) { $cycle_end_mm = 1; $cycle_end_yy++; }
  my $cycle_end = sprintf('%04d-%02d-%02d', $cycle_end_yy, $cycle_end_mm, $dd);
  # subtract 1 day from cycle_end
  # Easier: use SQL-Ledger's add_date via form
  $cycle_end = $one->add_date(\%myconfig, $one->add_date(\%myconfig, $cycle_start, 1, 'month'), -1, 'day');
  $prev_start = $one->add_date(\%myconfig, $cycle_start, -1, 'month');
  $prev_end = $one->add_date(\%myconfig, $cycle_start, -1, 'day');
  my $period = (lc($row->{billing_type} || '') eq 'pascabayar')
    ? "$prev_start s/d $prev_end"
    : "$cycle_start s/d $cycle_end";

  $one->{period} = $period;
  $one->{notes} = "";
  $one->{intnotes} = "Dibuat oleh generate-invoice-cron.pl";
  $one->{description} = $row->{part_description};

  # Satu baris: item paket dari Goods & Services.
  $one->{id_1}          = $row->{part_id};
  $one->{qty_1}         = 1;
  $one->{sellprice_1}   = $row->{sellprice};
  $one->{cost_1}        = 0;
  $one->{discount_1}    = 0;
  $one->{description_1} = $row->{part_description};
  $one->{taxaccounts_1} = '';

  # Pajak mengikuti item paket (partstax), bukan pajak customer.
  $tax_sth->execute($row->{part_id});
  my @taxes;
  while (my $t = $tax_sth->fetchrow_hashref) {
    push @taxes, $t->{accno};
    $one->{ $t->{accno}.'_rate' }        = $t->{rate} || 0;
    $one->{ $t->{accno}.'_description' } = $t->{description} || '';
    $one->{ $t->{accno}.'_taxnumber' }   = '';
  }
  $tax_sth->finish;
  $one->{taxaccounts} = join ' ', @taxes;

  # Guard: jangan dobel untuk customer+cycle yang sama, termasuk invoice
  # lama yang billing_cycle-nya kosong tetapi transdate-nya = siklus.
  my ($exists_now) = $dbh->selectrow_array(
    qq|SELECT id FROM ar
        WHERE customer_id = $row->{customer_id}
          AND (billing_cycle = date '$cycle'
               OR (billing_cycle IS NULL AND invoice = true
                   AND transdate = date '$cycle'))
        LIMIT 1|);
  if ($exists_now) {
    print "SKIP $row->{name} $cycle: sudah ada invoice\n";
    next;
  }

  my $ok = eval { IS->post_invoice(\%myconfig, $one, $dbh) };
  if ($ok && !$@) {
    $created++;
    print "OK   $row->{name} $cycle $one->{invnumber}\n";
  } else {
    my $err = $@ || 'post_invoice gagal';
    $err =~ s/\s+$//;
    eval { $dbh->rollback };
    if ($err =~ /ar_billing_cycle_key|duplicate key value/i) {
      print "SKIP $row->{name} $cycle: sudah ada invoice (duplikat dicegah)\n";
    } else {
      $failed++;
      print "FAIL $row->{name} $cycle: $err\n";
    }
  }
}

$sth->finish;
$tax_sth->finish;
$dbh->disconnect;

print "Selesai: $created invoice dibuat, $failed gagal.\n";
exit($failed ? 1 : 0);
