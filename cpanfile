requires 'perl', '5.010';
requires 'DBI';
requires 'DBD::Pg';
requires 'Plack';
requires 'CGI::Compile';
requires 'CGI::Emulate::PSGI';

on test => sub {
    requires 'Test::More';
};

on develop => sub {
    requires 'Starman';
};
