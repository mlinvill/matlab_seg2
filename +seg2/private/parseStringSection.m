function [pairs, headers] = parseStringSection(bytes, stringTerminator, lineTerminator, byteOrder)
%SEG2.PRIVATE.PARSESTRINGSECTION Parse SEG-2 free-form key/value strings.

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
bytes = uint8(bytes(:)).';

pairs = struct('Key', {}, 'Value', {});
if isempty(bytes)
    headers = struct();
    return;
end

offset = 1;
while offset + 1 <= numel(bytes)
    stringLength = bytesToUint16(bytes(offset:offset + 1).', byteOrder);
    stringLength = double(stringLength);

    if stringLength == 0
        break;
    end
    if stringLength < 2
        break;
    end

    nextOffset = offset + stringLength;
    if nextOffset - 1 > numel(bytes)
        thisBytes = bytes(offset + 2:end);
        offset = numel(bytes) + 1;
    else
        thisBytes = bytes(offset + 2:nextOffset - 1);
        offset = nextOffset;
    end

    if ~isempty(stringTerminator)
        termIdx = strfind(thisBytes, stringTerminator); %#ok<STRIFCND>
        if ~isempty(termIdx)
            thisBytes = thisBytes(1:termIdx(1) - 1);
        end
    end

    if isempty(thisBytes)
        continue;
    end

    text = strtrim(char(thisBytes));
    if isempty(text)
        continue;
    end

    splitIdx = regexp(text, '[\t ]', 'once');
    if isempty(splitIdx)
        key = upper(strtrim(text));
        value = '';
    else
        key = upper(strtrim(text(1:splitIdx - 1)));
        valueText = strtrim(text(splitIdx + 1:end));
        if strcmpi(key, 'NOTE')
            if isempty(valueText)
                value = {};
            else
                value = strsplit(valueText, char(lineTerminator));
            end
        else
            value = valueText;
        end
    end

    if isempty(key)
        continue;
    end

    pairs(end + 1) = struct('Key', key, 'Value', {value}); %#ok<AGROW>
end

headers = pairsToStruct(pairs);
end
