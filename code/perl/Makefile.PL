use strict;
use warnings;
use ExtUtils::MakeMaker;

WriteMakefile(
    NAME         => 'BWRE',
    VERSION_FROM => 'lib/BWRE.pm',
    ABSTRACT     => 'BWRE/1 self-rendered window engine (layout, hit-test, interaction)',
    AUTHOR       => 'BWRE',
    LICENSE      => 'perl',
    EXE_FILES    => ['bin/bwre.pl'],
    PREREQ_PM    => { 'Encode' => 0, 'FindBin' => 0 },
);
