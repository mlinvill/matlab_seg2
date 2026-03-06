function pairs = normalizeStringPairs(headers)
%SEG2.PRIVATE.NORMALIZESTRINGPAIRS Normalize header containers to Key/Value pairs.

pairs = struct('Key', {}, 'Value', {});

if isempty(headers)
    return;
end

if isa(headers, 'containers.Map')
    keys = headers.keys;
    for i = 1:numel(keys)
        pairs(end + 1) = struct( ... %#ok<AGROW>
            'Key', localNormalizeKey(keys{i}), ...
            'Value', {localNormalizeValue(headers(keys{i}))});
    end
    return;
end

if isstruct(headers) && isfield(headers, 'Key') && isfield(headers, 'Value')
    for i = 1:numel(headers)
        pairs(end + 1) = struct( ... %#ok<AGROW>
            'Key', localNormalizeKey(headers(i).Key), ...
            'Value', {localNormalizeValue(headers(i).Value)});
    end
    return;
end

if isstruct(headers)
    if numel(headers) ~= 1
        error('seg2:private:normalizeStringPairs:invalidStructArray', ...
            'Struct input must be scalar unless using Key/Value struct format.');
    end
    names = fieldnames(headers);
    for i = 1:numel(names)
        key = names{i};
        val = headers.(key);
        pairs(end + 1) = struct( ... %#ok<AGROW>
            'Key', localNormalizeKey(key), ...
            'Value', {localNormalizeValue(val)});
    end
    return;
end

if iscell(headers)
    if isempty(headers)
        return;
    end
    if size(headers, 2) ~= 2
        error('seg2:private:normalizeStringPairs:invalidCellShape', ...
            'Cell headers must be N-by-2 with {Key, Value} rows.');
    end
    for i = 1:size(headers, 1)
        pairs(end + 1) = struct( ... %#ok<AGROW>
            'Key', localNormalizeKey(headers{i, 1}), ...
            'Value', {localNormalizeValue(headers{i, 2})});
    end
    return;
end

error('seg2:private:normalizeStringPairs:unsupportedType', ...
    'Unsupported header container of class %s.', class(headers));
end

function key = localNormalizeKey(keyIn)
if isstring(keyIn)
    keyIn = char(keyIn);
end
if ~ischar(keyIn)
    error('seg2:private:normalizeStringPairs:invalidKeyType', ...
        'Header key must be text.');
end
key = upper(strtrim(keyIn));
key = regexprep(key, '\s+', '_');
if isempty(key)
    error('seg2:private:normalizeStringPairs:emptyKey', ...
        'Header key cannot be empty.');
end
end

function value = localNormalizeValue(valueIn)
if isstring(valueIn)
    if isscalar(valueIn)
        value = char(valueIn);
    else
        value = cellstr(valueIn(:).');
    end
    return;
end

if ischar(valueIn)
    if size(valueIn, 1) <= 1
        value = valueIn;
    else
        value = cellstr(valueIn);
    end
    return;
end

if isnumeric(valueIn) || islogical(valueIn)
    if isscalar(valueIn)
        value = sprintf('%.15g', double(valueIn));
    else
        value = sprintf('%.15g ', double(valueIn(:)));
        value = strtrim(value);
    end
    return;
end

if iscell(valueIn)
    if isempty(valueIn)
        value = {};
        return;
    end
    value = cell(size(valueIn));
    for i = 1:numel(valueIn)
        this = valueIn{i};
        if isstring(this)
            this = char(this);
        elseif isnumeric(this) || islogical(this)
            this = sprintf('%.15g', double(this));
        elseif ~ischar(this)
            error('seg2:private:normalizeStringPairs:invalidCellValue', ...
                'Cell header values must contain text/numeric scalars.');
        end
        value{i} = this;
    end
    return;
end

error('seg2:private:normalizeStringPairs:invalidValueType', ...
    'Unsupported header value type: %s', class(valueIn));
end
