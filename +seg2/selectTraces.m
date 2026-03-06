function out = selectTraces(seg2Struct, indices)
%SEG2.SELECTTRACES Return a SEG-2 struct containing only selected traces.
%   S2 = SEG2.SELECTTRACES(S, INDICES)

if ~isstruct(seg2Struct) || ~isfield(seg2Struct, 'traces')
    error('seg2:selectTraces:invalidInput', ...
        'First input must be a SEG-2 struct containing ''traces''.');
end

if islogical(indices)
    if numel(indices) ~= numel(seg2Struct.traces)
        error('seg2:selectTraces:invalidMask', ...
            'Logical mask must match number of traces.');
    end
    indices = find(indices);
else
    validateattributes(indices, {'numeric'}, {'vector', 'integer', 'positive'});
end

indices = double(indices(:)).';
if any(indices > numel(seg2Struct.traces))
    error('seg2:selectTraces:outOfRange', ...
        'Trace index exceeds available traces (%d).', numel(seg2Struct.traces));
end

out = seg2Struct;
out.traces = seg2Struct.traces(indices);
out.numTraces = uint16(numel(out.traces));
if isfield(out, 'tracePointers')
    out.tracePointers = out.tracePointers(indices);
end
end
