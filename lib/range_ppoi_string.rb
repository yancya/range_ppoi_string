require "range_ppoi_string/version"

# Converts between arrays and "range ppoi" strings such as `"1-3,5,7"`.
#
# A range ppoi string is a comma-separated list of segments. Each segment is
# either a single value (`5`) or an inclusive range written as `first-last`
# (`1-3`).
#
# There are two ways to use it:
#
# * the module functions {dump} and {parse}, which are the primary API;
# * the refinements, enabled with `using RangePpoiString`, which add
#   `Array#to_s` and `String#to_a` as thin wrappers around the module
#   functions.
#
# The refinements are lexically scoped: they are active from the `using` line
# to the end of that file, and nowhere else. Within that scope `Array#to_s` is
# replaced for every array, which also changes string interpolation of
# arrays. Use the module functions to avoid this.
#
# @example Module functions
#   RangePpoiString.dump([1, 2, 3, 5, 7])           #=> "1-3,5,7"
#   RangePpoiString.parse("1-3,5,7")                #=> ["1", "2", "3", "5", "7"]
#   RangePpoiString.parse("1-3,5,7", type: Integer) #=> [1, 2, 3, 5, 7]
#
# @example Refinements
#   using RangePpoiString
#
#   [1, 2, 3, 5, 7].to_s         #=> "1-3,5,7"
#   "1-3,5,7".to_a               #=> ["1", "2", "3", "5", "7"]
#   "1-3,5,7".to_a(type: Integer) #=> [1, 2, 3, 5, 7]
module RangePpoiString
  # Raised by {dump} (and the refined `Array#to_s`) when an element does not
  # respond to `next`, so consecutive elements cannot be detected.
  #
  # The message lists the offending elements.
  #
  # @example
  #   RangePpoiString.dump([1.5, 2.5]) # raises RangePpoiString::NoNextError
  #   RangePpoiString.dump([1, nil])   # raises RangePpoiString::NoNextError
  class NoNextError < StandardError; end

  # Raised by {parse} (and the refined `String#to_a`) when the input is not a
  # valid range ppoi string, when a value does not fit the requested `type:`,
  # or when the result would hold more values than `limit:` allows.
  #
  # @example Malformed input
  #   RangePpoiString.parse("3-1")  # raises RangePpoiString::ParseError
  #   RangePpoiString.parse("1,,2") # raises RangePpoiString::ParseError
  #   RangePpoiString.parse("abc-") # raises RangePpoiString::ParseError
  #
  # @example A value that does not fit the requested type
  #   RangePpoiString.parse("a-c", type: Integer) # raises RangePpoiString::ParseError
  #
  # @example Too many values
  #   RangePpoiString.parse("1-3", limit: 2) # raises RangePpoiString::ParseError
  class ParseError < StandardError; end

  # @private
  HAVE_NEXT = -> (o) { o.respond_to?(:next) }

  # @private
  INTEGER = /\A-?\d+\z/
  # @private
  ENDPOINT = /(?:-?\d+|[^-]+)/
  # @private
  SINGLE_VALUE = /\A#{ENDPOINT}\z/
  # @private
  RANGE_SEGMENT = /\A(#{ENDPOINT})-(#{ENDPOINT})\z/

  module_function

  # Converts a collection into a range ppoi string.
  #
  # Duplicates are removed and the elements are sorted. Each run of
  # consecutive elements (`a.next == b`) is then written as `first-last`, and
  # every other element is written on its own. The argument is not modified.
  #
  # Integers are the primary use case. Strings are accepted too, with two
  # restrictions:
  #
  # * a string must not be empty, must not contain `,`, and must not contain
  #   `-` unless it is the sign of a negative integer such as `"-2"`;
  # * strings that spell a negative integer (`"-2"`) or a zero-padded integer
  #   (`"01"`) are always written one by one, never as a range, so that their
  #   spelling survives.
  #
  # Strings are sorted as strings, not as numbers (see the `%w[9 10 11]` example).
  #
  # @param array [Enumerable] the elements to convert; each must respond to
  #   `next`, and all of them must be comparable with each other
  # @return [String] the range ppoi string; `""` for an empty collection
  # @raise [NoNextError] if any element does not respond to `next`
  # @raise [ArgumentError] if a String element cannot be represented (see
  #   above), or if the elements cannot be sorted together (for example a mix
  #   of Integers and Strings)
  #
  # @example Integers
  #   RangePpoiString.dump([1, 2, 3, 5, 7])   #=> "1-3,5,7"
  #   RangePpoiString.dump([7, 3, 1, 3, 2])   #=> "1-3,7"
  #   RangePpoiString.dump([-3, -2, -1, 5])   #=> "-3--1,5"
  #   RangePpoiString.dump([])                #=> ""
  #
  # @example Strings
  #   RangePpoiString.dump(%w[a b c z]) #=> "a-c,z"
  #   RangePpoiString.dump(%w[01 02])   #=> "01,02"
  #   RangePpoiString.dump(%w[9 10 11]) #=> "10-11,9"
  #
  # @example Elements that cannot be converted
  #   RangePpoiString.dump([1.5])    # raises RangePpoiString::NoNextError
  #   RangePpoiString.dump(["a-b"])  # raises ArgumentError
  #   RangePpoiString.dump([1, "a"]) # raises ArgumentError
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

  # @private
  SUPPORTED_TYPES = [nil, Integer].freeze

  # The default for the `limit:` keyword of {parse}: the largest number of
  # values a single call returns unless a different limit is given.
  DEFAULT_LIMIT = 100_000

  # Converts a range ppoi string into an array.
  #
  # The string is split on `,`. Each segment is a single value or a
  # `first-last` range, where an endpoint is either a decimal integer with an
  # optional minus sign, or any run of characters without `-`. A range is
  # expanded inclusively:
  #
  # * when both endpoints are integers, as an integer range (`"8-10"` yields
  #   8, 9 and 10; leading zeros are not kept);
  # * otherwise, as a String range (`"a-c"` yields `"a"`, `"b"` and `"c"`).
  #
  # Values are returned in the order they are written. Nothing is sorted and
  # duplicates are kept.
  #
  # @param string [String] the range ppoi string
  # @param type [nil, Integer] the class of the returned values: `nil` for
  #   Strings, `Integer` for Integers. With `Integer`, every single value and
  #   every range endpoint must be an integer.
  # @param limit [Integer] the largest number of values to return, counted
  #   across all segments; a nonnegative Integer
  # @return [Array<String>, Array<Integer>] the values; `[]` for `""`
  # @raise [ParseError] if a segment is empty (`"1,,2"`, `"1,"`), has a
  #   dangling `-` (`"abc-"`, `"-abc"`), is a reversed range (`"3-1"`), does
  #   not fit `type: Integer`, or if the result would exceed `limit`
  # @raise [ArgumentError] if `type` is neither `nil` nor `Integer`, or if
  #   `limit` is not a nonnegative Integer
  #
  # @example Strings (the default)
  #   RangePpoiString.parse("1-3,5,7") #=> ["1", "2", "3", "5", "7"]
  #   RangePpoiString.parse("a-c,z")   #=> ["a", "b", "c", "z"]
  #   RangePpoiString.parse("")        #=> []
  #
  # @example Integers
  #   RangePpoiString.parse("1-3,5,7", type: Integer) #=> [1, 2, 3, 5, 7]
  #   RangePpoiString.parse("-3--1,5", type: Integer) #=> [-3, -2, -1, 5]
  #   RangePpoiString.parse("3,1,2,2", type: Integer) #=> [3, 1, 2, 2]
  #
  # @example Round trip
  #   string = RangePpoiString.dump([1, 2, 3, 5, 7])
  #   RangePpoiString.parse(string, type: Integer) #=> [1, 2, 3, 5, 7]
  #
  # @example Limit
  #   RangePpoiString.parse("1-200000")                     # raises RangePpoiString::ParseError
  #   RangePpoiString.parse("1-200000", limit: 200_000).size #=> 200000
  #
  # @example Invalid input and invalid arguments
  #   RangePpoiString.parse("3-1")                # raises RangePpoiString::ParseError
  #   RangePpoiString.parse("a-c", type: Integer) # raises RangePpoiString::ParseError
  #   RangePpoiString.parse("1-3", type: Float)   # raises ArgumentError
  #   RangePpoiString.parse("1-3", limit: -1)     # raises ArgumentError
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
    # Refinement of `Array#to_s`, active only where `using RangePpoiString`
    # is in effect. Equivalent to `RangePpoiString.dump(self)`.
    #
    # Because this replaces `Array#to_s`, string interpolation of an array
    # changes too. `Array#inspect` is not affected.
    #
    # @return [String] the range ppoi string
    # @raise [NoNextError] see {RangePpoiString.dump}
    # @raise [ArgumentError] see {RangePpoiString.dump}
    # @see RangePpoiString.dump
    #
    # @example
    #   using RangePpoiString
    #
    #   [1, 2, 3, 5, 7].to_s  #=> "1-3,5,7"
    #   "#{[1, 2, 3]}"        #=> "1-3"
    #   [1, 2, 3].inspect     #=> "[1, 2, 3]"
    #   [1.5].to_s            # raises RangePpoiString::NoNextError
    def to_s
      RangePpoiString.dump(self)
    end
  end

  refine String do
    # Refinement that adds `String#to_a`, active only where
    # `using RangePpoiString` is in effect. Equivalent to
    # `RangePpoiString.parse(self, type: type, limit: limit)`.
    #
    # @param type [nil, Integer] see {RangePpoiString.parse}
    # @param limit [Integer] see {RangePpoiString.parse}
    # @return [Array<String>, Array<Integer>] the values
    # @raise [ParseError] see {RangePpoiString.parse}
    # @raise [ArgumentError] see {RangePpoiString.parse}
    # @see RangePpoiString.parse
    #
    # @example
    #   using RangePpoiString
    #
    #   "1-3,5,7".to_a                #=> ["1", "2", "3", "5", "7"]
    #   "1-3,5,7".to_a(type: Integer) #=> [1, 2, 3, 5, 7]
    #   "3-1".to_a                    # raises RangePpoiString::ParseError
    def to_a(type: nil, limit: DEFAULT_LIMIT)
      RangePpoiString.parse(self, type: type, limit: limit)
    end
  end
end
