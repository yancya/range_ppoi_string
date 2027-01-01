# RangePpoiString

Convert an array to a "range ppoi" string such as `"1-3,5,7"`, and back.

```ruby
RangePpoiString.dump([1, 2, 3, 5, 7])           #=> "1-3,5,7"
RangePpoiString.parse("1-3,5,7", type: Integer) #=> [1, 2, 3, 5, 7]
```

A range ppoi string is a comma-separated list of segments. Each segment is a single value (`5`) or an inclusive range written as `first-last` (`1-3`).

> **Note:** This README describes the `master` branch. The latest released version, 0.2.0, only has the refinements (`Array#to_s` and `String#to_a` without keyword arguments). The module functions, `type:`, `limit:` and `ParseError` are not released yet.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'range_ppoi_string'
```

And then execute:

    $ bundle

Or install it yourself as:

    $ gem install range_ppoi_string

Ruby 3.2 or later is required.

## Usage

### Module functions

`RangePpoiString.dump` and `RangePpoiString.parse` are the primary API. They do not change any core class.

```ruby
require 'range_ppoi_string'

RangePpoiString.dump([1, 2, 3, 5, 7]) #=> "1-3,5,7"
RangePpoiString.dump([7, 3, 1, 3, 2]) #=> "1-3,7"
RangePpoiString.dump([-3, -2, -1, 5]) #=> "-3--1,5"

RangePpoiString.parse("1-3,5,7")                #=> ["1", "2", "3", "5", "7"]
RangePpoiString.parse("1-3,5,7", type: Integer) #=> [1, 2, 3, 5, 7]
RangePpoiString.parse("-3--1,5", type: Integer) #=> [-3, -2, -1, 5]
```

`parse` returns strings unless you pass `type: Integer`. Pass it to get back the integers you dumped:

```ruby
string = RangePpoiString.dump([1, 2, 3, 5, 7])

RangePpoiString.parse(string)                #=> ["1", "2", "3", "5", "7"]
RangePpoiString.parse(string, type: Integer) #=> [1, 2, 3, 5, 7]
```

`parse` refuses to build more than 100,000 values (`RangePpoiString::DEFAULT_LIMIT`), so that a short string such as `"1-999999999"` cannot exhaust memory. The limit counts the values of all segments together. Pass `limit:` to change it:

```ruby
RangePpoiString.parse("1-200000")                      # raises RangePpoiString::ParseError
RangePpoiString.parse("1-200000", limit: 200_000).size #=> 200000
```

### Refinements

As an alternative, `using RangePpoiString` refines `Array#to_s` and adds `String#to_a`. Both are thin wrappers around the module functions and accept the same arguments.

```ruby
require 'range_ppoi_string'
using RangePpoiString

s = [1, *3..5, 7, 11].to_s #=> "1,3-5,7,11"
s.to_a                     #=> ["1", "3", "4", "5", "7", "11"]
s.to_a(type: Integer)      #=> [1, 3, 4, 5, 7, 11]
```

Things to know before you use the refinements:

- **They are lexically scoped.** They take effect from the `using` line to the end of that file (or of the enclosing `module` / `class` body), and nowhere else. Other files, including the code that calls yours, keep the ordinary `Array#to_s`.
- **`Array#to_s` is replaced, not added.** Inside the scope, every array is affected, not only the ones you meant to convert. String interpolation calls `to_s`, so it changes as well. `inspect` and `p` do not.
- **An array that cannot be converted raises.** With the ordinary `Array#to_s` any array can be turned into a string. Inside the scope, `[1.5].to_s` raises `RangePpoiString::NoNextError`.

```ruby
using RangePpoiString

"pages: #{[1, 2, 3]}" #=> "pages: 1-3"
[1, 2, 3].inspect     #=> "[1, 2, 3]"
[1.5].to_s            # raises RangePpoiString::NoNextError
```

If any of this is a problem, use the module functions.

## Behavior

Every row below is executed by the test suite.

### `dump`

`dump` removes duplicates, sorts the elements, and writes each run of consecutive elements (`a.next == b`) as `first-last`. The argument is not modified.

| Call | Result |
|---|---|
| `RangePpoiString.dump([1, 2, 3, 5, 7])` | `"1-3,5,7"` |
| `RangePpoiString.dump([7, 3, 1, 3, 2])` | `"1-3,7"` |
| `RangePpoiString.dump([])` | `""` |
| `RangePpoiString.dump([-3, -2, -1, 5])` | `"-3--1,5"` |
| `RangePpoiString.dump(1..3)` | `"1-3"` |
| `RangePpoiString.dump(%w[a b c z])` | `"a-c,z"` |
| `RangePpoiString.dump(%w[1 2 3])` | `"1-3"` |
| `RangePpoiString.dump(%w[01 02])` | `"01,02"` |
| `RangePpoiString.dump(%w[-2 -1])` | `"-1,-2"` |
| `RangePpoiString.dump(%w[9 10 11])` | `"10-11,9"` |
| `RangePpoiString.dump([1.5])` | raises `RangePpoiString::NoNextError` |
| `RangePpoiString.dump(["a-b"])` | raises `ArgumentError` |
| `RangePpoiString.dump(["a,b"])` | raises `ArgumentError` |
| `RangePpoiString.dump([""])` | raises `ArgumentError` |
| `RangePpoiString.dump([1, "a"])` | raises `ArgumentError` |

Integers are the primary use case. Strings work with these rules:

- A string must not be empty, must not contain `,`, and must not contain `-` unless it is the sign of a negative integer (`"-2"`). Anything else could not be told apart from the syntax when parsed.
- Strings that spell a negative integer (`"-2"`) or a zero-padded integer (`"01"`) are written one by one and never as a range, so that their spelling survives.
- Strings are sorted as strings, not as numbers. That is why `%w[9 10 11]` becomes `"10-11,9"`.

### `parse`

`parse` splits the string on `,` and expands each `first-last` segment inclusively. An endpoint is either a decimal integer with an optional minus sign, or any run of characters without `-`. Values come back in the order they are written: nothing is sorted and duplicates are kept.

| Call | Result |
|---|---|
| `RangePpoiString.parse("1-3,5,7")` | `["1", "2", "3", "5", "7"]` |
| `RangePpoiString.parse("1-3,5,7", type: Integer)` | `[1, 2, 3, 5, 7]` |
| `RangePpoiString.parse("")` | `[]` |
| `RangePpoiString.parse("a-c,z")` | `["a", "b", "c", "z"]` |
| `RangePpoiString.parse("-3")` | `["-3"]` |
| `RangePpoiString.parse("-3--1", type: Integer)` | `[-3, -2, -1]` |
| `RangePpoiString.parse("-2-1", type: Integer)` | `[-2, -1, 0, 1]` |
| `RangePpoiString.parse("3,1,2,2", type: Integer)` | `[3, 1, 2, 2]` |
| `RangePpoiString.parse("5-5")` | `["5"]` |
| `RangePpoiString.parse("01-03")` | `["1", "2", "3"]` |
| `RangePpoiString.parse("1-3", limit: 3)` | `["1", "2", "3"]` |
| `RangePpoiString.parse("3-1")` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("1,,2")` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("1,")` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("abc-")` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("-abc")` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("a", type: Integer)` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("a-c", type: Integer)` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("1-3", limit: 2)` | raises `RangePpoiString::ParseError` |
| `RangePpoiString.parse("1-3", type: Float)` | raises `ArgumentError` |
| `RangePpoiString.parse("1-3", limit: -1)` | raises `ArgumentError` |

### Errors

| Error | Raised by | When |
|---|---|---|
| `RangePpoiString::NoNextError` | `dump` | An element does not respond to `next`. |
| `ArgumentError` | `dump` | A string element cannot be represented, or the elements cannot be sorted together. |
| `RangePpoiString::ParseError` | `parse` | The input is malformed (empty segment, dangling `-`, reversed range), a value does not fit `type: Integer`, or the result would exceed `limit:`. |
| `ArgumentError` | `parse` | `type:` is neither `nil` nor `Integer`, or `limit:` is not a nonnegative integer. |

`NoNextError` and `ParseError` both inherit from `StandardError`. The refinements raise the same errors as the module functions they wrap.

### Not settled before 1.0

The following are still under discussion and may change before 1.0.0:

- which method names the refinements use ([#9](https://github.com/yancya/range_ppoi_string/issues/9));
- whether `parse` returns strings or integers by default ([#10](https://github.com/yancya/range_ppoi_string/issues/10));
- which inputs other than integers are supported ([#11](https://github.com/yancya/range_ppoi_string/issues/11)).

## API documentation

Every public method and error class has a YARD docstring with examples in [`lib/range_ppoi_string.rb`](lib/range_ppoi_string.rb).

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake test` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

The examples in this README and in the docstrings are part of the test suite (`test/doc_examples_test.rb`). A line written as `code #=> value` or `code # raises ErrorClass`, and each row of the behavior tables, is executed and compared with the documented result.

To install this gem onto your local machine, run `bundle exec rake install`.

To release a new version:

1. Bump the version number in `lib/range_ppoi_string/version.rb`
2. Commit the change and push it to `master`
3. Tag the commit `vX.Y.Z` and push the tag: `git tag vX.Y.Z && git push origin vX.Y.Z`

Pushing a `v*` tag triggers `.github/workflows/release.yml`, which builds the gem and publishes it to [rubygems.org](https://rubygems.org) via RubyGems' Trusted Publisher (no API key required) and creates a GitHub Release.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/yancya/range_ppoi_string.

## License

The gem is available as open source under the terms of the [MIT License](LICENSE).
