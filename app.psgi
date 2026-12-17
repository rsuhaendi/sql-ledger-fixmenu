#!/usr/bin/env perl
#=====================================================================
# SQL-Ledger ERP - PSGI entry point
#
# Menjalankan aplikasi yang sama (script CGI lama) di server PSGI/Plack
# tanpa mengubah logika bisnis maupun database:
#
#   plackup app.psgi                          # server bawaan, untuk tes
#   plackup -s Starman --workers 4 app.psgi   # untuk produksi
#
# Hanya script *.pl di root, folder aset (css/js/images), index.html dan
# favicon.ico yang dilayani. File konfigurasi, users/, sql/, .git dan
# setup.pl tidak pernah terekspos.
#=====================================================================
use strict;
use warnings;

use FindBin ();
use Plack::App::CGIBin;
use Plack::App::File;

my $root = $ENV{SQL_LEDGER_ROOT} || $FindBin::Bin;
chdir $root or die "Tidak bisa chdir ke $root: $!";

# Mode aman: tiap request dijalankan sebagai proses CGI baru, sama persis
# dengan Apache CGI. Mode in-process (lebih cepat) belum aman untuk aplikasi
# ini karena script lama masih bergantung pada state proses yang bersih.
my $cgi  = Plack::App::CGIBin->new(root => $root, exec_cb => sub { 1 })->to_app;
my $file = Plack::App::File->new(root => $root)->to_app;

# Script yang tidak boleh dijalankan lewat web.
my %denied_script = map { $_ => 1 } qw(setup);

my $app = sub {
    my $env  = shift;
    my $path = $env->{PATH_INFO} || '/';

    # Aset statis.
    if ($path =~ m{^/(?:css|js|images)/[A-Za-z0-9._/-]+$} && $path !~ m{(?:^|/)\.\.(?:/|$)}) {
        return $file->($env);
    }

    if ($path eq '/') {
        $env->{PATH_INFO} = '/index.html';
        return $file->($env);
    }

    if ($path =~ m{^/(?:index\.html|favicon\.ico)$}) {
        return $file->($env);
    }

    # Entry point CGI: hanya wrapper *.pl di root (mis. login.pl, ar.pl).
    if ($path =~ m{^/([A-Za-z0-9_-]+)\.pl$} && !$denied_script{$1}) {
        return $cgi->($env);
    }

    return [ 404, [ 'Content-Type' => 'text/plain; charset=utf-8' ], [ "Not Found\n" ] ];
};

$app;
