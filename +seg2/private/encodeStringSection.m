function bytes = encodeStringSection(headers, stringTerminator, lineTerminator, byteOrder)
%SEG2.PRIVATE.ENCODESTRINGSECTION Encode SEG-2 free-form key/value strings.

if nargin < 2 || isempty(stringTerminator)
    stringTerminator = uint8(0);
end
if nargin < 3 || isempty(lineTerminator)
    lineTerminator = uint8([13 10]);
end
if nargin < 4 || isempty(byteOrder)
    byteOrder = 'little';
end

stringTerminator = uint8(stringTerminator(:)).';
lineTerminator = uint8(lineTerminator(:)).';
pairs = normalizeStringPairs(headers);

chunks = cell(1, numel(pairs) + 1);

for i = 1:numel(pairs)
    key = char(pairs(i).Key);
    value = pairs(i).Value;
    valueText = localValueToText(value, lineTerminator);

    if isempty(valueText)
        text = key;
    else
        text = [key, ' ', valueText]; %#ok<AGROW>
    end
    payload = uint8(text);

    stringLength = 2 + numel(payload) + numel(stringTerminator);
    if stringLength > double(intmax('uint16'))
        error('seg2:private:encodeStringSection:stringTooLong', ...
            'Header string for key "%s" exceeds uint16 length.', key);
    end

    chunks{i} = [ ...
        uint16ToBytes(uint16(stringLength), byteOrder), ...
        payload, ...
        stringTerminator];
end

chunks{end} = uint16ToBytes(uint16(0), byteOrder);
bytes = uint8([chunks{:}]);
end

function text = localValueToText(value, lineTerminator)
if isempty(value)
    text = '';
    return;
end

if iscell(value)
    lines = cell(size(value));
    for i = 1:numel(value)
        this = value{i};
        if isstring(this)
            this = char(this);
        elseif isnumeric(this) || islogical(this)
            this = sprintf('%.15g', double(this));
        end
        lines{i} = char(this);
    end
    text = strjoin(lines, char(lineTerminator));
    return;
end

if isstring(value)
    value = char(value);
elseif isnumeric(value) || islogical(value)
    value = sprintf('%.15g', double(value));
end

text = char(value);
end
