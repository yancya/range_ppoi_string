require "range_ppoi_string/version"

module RangePpoiString
  class NoNextError < StandardError; end
  class ParseError < StandardError; end

  HAVE_NEXT = -> (o) { o.respond_to?(:next) }

  INTEGER = /\A-?\d+\z/
  ENDPOINT = /(?:-?\d+|[^-]+)/
  SINGLE_VALUE = /\A#{ENDPOINT}\z/
  RANGE_SEGMENT = /\A(#{ENDPOINT})-(#{ENDPOINT})\z/

  module_function

  def dump(array)
    unless array.all?(&HAVE_NEXT)
      raise NoNextError.new("No next method: #{array.reject(&HAVE_NEXT).inspect}")
    end

    array.each do |value|
      next unless value.is_a?(String)
      if value.include?(",") || !SINGLE_VALUE.match?(value)
        raise ArgumentError, "Unrepresentable string: #{value.inspect}"
      end
    end

    array.uniq.sort.each_with_object([[]]) { |o, res|
      res.push([]) if res.empty?

      if res.last.empty? || res.last.last.next == o
        res.last.push(o)
      else
        res.push([o])
      end
    }.map { |a|
      first = a.first
      # String#next increments the magnitude of negatives and preserves padding.
      next a if first.is_a?(String) && first.match?(/\A(?:-\d+|0\d+)\z/)

      case a.size
      when 0, 1
        a[0]
      else
        "#{a[0]}-#{a[-1]}"
      end
    }.join(",")
  end

  SUPPORTED_TYPES = [nil, Integer].freeze

  DEFAULT_LIMIT = 100_000

  def parse(string, type: nil, limit: DEFAULT_LIMIT)
    raise ArgumentError, "Unsupported type: #{type.inspect}" unless SUPPORTED_TYPES.include?(type)
    raise ArgumentError, "Invalid limit" unless limit.is_a?(Integer) && limit >= 0

    result = []
    string.split(",", -1) do |s|
      raise ParseError, "Empty segment in: #{string.inspect}" if s.empty?
      raise ParseError, "Too many values" if result.size >= limit

      if (match = RANGE_SEGMENT.match(s))
        a, b = match.captures
        if INTEGER.match?(a) && INTEGER.match?(b)
          range = a.to_i..b.to_i
          raise ParseError, "Too many values" if range.size > limit - result.size
        elsif type == Integer
          raise ParseError, "Not an integer range: #{s.inspect}"
        else
          range = a..b
        end

        before = result.size
        range.each do |value|
          raise ParseError, "Too many values" if result.size >= limit
          result << (type == Integer ? value : value.to_s)
        end
        raise ParseError, "Reversed range in segment: #{s.inspect}" if result.size == before
      elsif SINGLE_VALUE.match?(s)
        begin
          result << (type == Integer ? Integer(s, 10) : s)
        rescue ArgumentError
          raise ParseError, "Not an integer: #{s.inspect}"
        end
      else
        raise ParseError, "Dangling dash in segment: #{s.inspect}"
      end
    end
    result
  end

  refine Array do
    def to_s
      RangePpoiString.dump(self)
    end
  end

  refine String do
    def to_a(type: nil, limit: DEFAULT_LIMIT)
      RangePpoiString.parse(self, type: type, limit: limit)
    end
  end
end
