function value = getHeaderValue(headers, key, defaultValue, varargin)
%SEG2.GETHEADERVALUE Get a header value by key from SEG-2 header containers.
%   V = SEG2.GETHEADERVALUE(HEADERS, KEY, DEFAULTVALUE)
%
%   HEADERS can be:
%     - struct array with fields Key/Value
%     - scalar struct of key/value fields
%
%   Name-value options:
%     'Numeric' (default false): convert to double using STR2DOUBLE.
%     'CaseSensitive' (default false): case-sensitive key match.

if nargin < 3
    defaultValue = [];
end

validateattributes(key, {'char', 'string'}, {'scalartext'}, mfilename, 'key', 2);
key = char(key);

p = inputParser;
p.FunctionName = 'seg2.getHeaderValue';
addParameter(p, 'Numeric', false, @(x) islogical(x) || isnumeric(x));
addParameter(p, 'CaseSensitive', false, @(x) islogical(x) || isnumeric(x));
parse(p, varargin{:});

numericOut = logical(p.Results.Numeric);
caseSensitive = logical(p.Results.CaseSensitive);

value = defaultValue;

if isempty(headers)
    value = localMaybeNumeric(value, numericOut);
    return;
end

if isstruct(headers) && isfield(headers, 'Key') && isfield(headers, 'Value')
    for i = 1:numel(headers)
        candidate = headers(i).Key;
        if localMatches(candidate, key, caseSensitive)
            value = headers(i).Value;
            value = localMaybeNumeric(value, numericOut);
            return;
        end
    end
elseif isstruct(headers) && isscalar(headers)
    if caseSensitive
        if isfield(headers, key)
            value = headers.(key);
        else
            validName = matlab.lang.makeValidName(key);
            if isfield(headers, validName)
                value = headers.(validName);
            end
        end
    else
        fields = fieldnames(headers);
        idx = find(strcmpi(fields, key), 1, 'first');
        if isempty(idx)
            validName = matlab.lang.makeValidName(key);
            idx = find(strcmpi(fields, validName), 1, 'first');
        end
        if ~isempty(idx)
            value = headers.(fields{idx});
        end
    end
    value = localMaybeNumeric(value, numericOut);
    return;
else
    error('seg2:getHeaderValue:invalidHeaders', ...
        'HEADERS must be a Key/Value struct array or a scalar struct.');
end

value = localMaybeNumeric(value, numericOut);
end

function tf = localMatches(a, b, caseSensitive)
if caseSensitive
    tf = strcmp(a, b);
else
    tf = strcmpi(a, b);
end
end

function value = localMaybeNumeric(value, numericOut)
if ~numericOut
    return;
end
if ischar(value) || (isstring(value) && isscalar(value))
    value = str2double(string(value));
elseif isnumeric(value) && isscalar(value)
    value = double(value);
else
    value = NaN;
end
end
