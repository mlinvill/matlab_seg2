% Run all SEG-2 toolkit tests.
% Run from project root:
%   addpath(genpath(pwd));
%   tests/run_all_tests

rootDir = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(rootDir));

run(fullfile(rootDir, 'tests', 'seg2_smoke_test.m'));
run(fullfile(rootDir, 'tests', 'seg2_api_test.m'));
run(fullfile(rootDir, 'tests', 'seg2_negative_fixture_test.m'));

fprintf('All SEG-2 tests completed successfully.\n');
