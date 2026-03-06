function out = info(filename, varargin)
%SEG2.INFO Read SEG-2 metadata without loading trace samples.
%   I = SEG2.INFO(FILENAME) returns the same struct as SEG2.READ, but with
%   empty trace data arrays.

out = seg2.read(filename, 'ReadData', false, varargin{:});
end
