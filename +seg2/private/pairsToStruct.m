function out = pairsToStruct(pairs)
%SEG2.PRIVATE.PAIRSTOSTRUCT Convert Key/Value pairs into a scalar struct.

out = struct();
if isempty(pairs)
    return;
end

for i = 1:numel(pairs)
    key = char(string(pairs(i).Key));
    key = strtrim(key);
    if isempty(key)
        continue;
    end

    fieldName = matlab.lang.makeValidName(upper(key));
    value = pairs(i).Value;

    if isfield(out, fieldName)
        existing = out.(fieldName);
        if ~iscell(existing)
            existing = {existing};
        end
        existing{end + 1} = value; %#ok<AGROW>
        out.(fieldName) = existing;
    else
        out.(fieldName) = value;
    end
end
end
