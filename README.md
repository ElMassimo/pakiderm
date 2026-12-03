Pakiderm [![Gem Version](https://img.shields.io/gem/v/pakiderm)](https://rubygems.org/gems/pakiderm) [![Build Status](https://github.com/ElMassimo/pakiderm/actions/workflows/ruby.yml/badge.svg?branch=main)](https://github.com/ElMassimo/pakiderm/actions/workflows/ruby.yml) [![Test Coverage](https://qlty.sh/gh/ElMassimo/projects/pakiderm/coverage.svg)](https://qlty.sh/gh/ElMassimo/projects/pakiderm) [![Maintainability](https://qlty.sh/gh/ElMassimo/projects/pakiderm/maintainability.svg)](https://qlty.sh/gh/ElMassimo/projects/pakiderm) [![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)
=====================

Allows you to easily memoize methods, with the best performance.

```ruby
class Stopwatch
  extend Pakiderm

  def start
    @started_at = Time.now
  end

  def stop
    elapsed_time
  end

  memoize
  def elapsed_time
    Time.now - @started_at
  end
end
```

The first call computes the result. Subsequent calls on the same object return the stored value, even if it is `nil` or `false`.

```ruby
stopwatch = Stopwatch.new
stopwatch.start
stopwatch.stop         # Example: 3.991826
stopwatch.elapsed_time #       => 3.991826
```

You can also pass a list of methods after defining them on the same class or module:

```ruby
memoize :complex_calculation, :api_response, :db_query
```

### Configuration ⚙️

You can configure Pakiderm at boot, before loading your memoized methods:

```ruby
# config/initializers/pakiderm.rb
Pakiderm.cache_prefix = ""
```

#### `cache_prefix`

_Default:_ `"pakiderm_"`

The prefix for memoized instance variables. Set it to `""` to use `@songs` for `songs` if your app reserves that name for memoization. With an empty prefix, methods that use the same instance variable share a cache: don’t memoize both an override and its `super` method.

## Background

`memoize` uses Prism to recompile the method in place from:

```ruby
  memoize
  def elapsed_time
    Time.now - @started_at
  end
```

to

```ruby
def elapsed_time
  return @elapsed_time if defined?(@elapsed_time)
  @elapsed_time = Time.now - @started_at
end
```

It performs just like writing it by hand, run the benchmarks with `bundle exec ruby --yjit benchmark/readers.rb`.

Unlike other techniques, this works well with alias and module prepend.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
