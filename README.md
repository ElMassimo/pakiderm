Pakiderm [![Gem Version](https://img.shields.io/gem/v/pakiderm)](https://rubygems.org/gems/pakiderm) [![Build Status](https://github.com/ElMassimo/pakiderm/actions/workflows/ruby.yml/badge.svg?branch=main)](https://github.com/ElMassimo/pakiderm/actions/workflows/ruby.yml) [![Test Coverage](https://qlty.sh/gh/ElMassimo/projects/pakiderm/coverage.svg)](https://qlty.sh/gh/ElMassimo/projects/pakiderm) [![Maintainability](https://qlty.sh/gh/ElMassimo/projects/pakiderm/maintainability.svg)](https://qlty.sh/gh/ElMassimo/projects/pakiderm) [![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)
=====================

Allows you to unobtrusively memoize methods without parameters. Pakiderm 3 requires Ruby 3.3.5 or newer.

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

## Background

Pakiderm 2 used `Module#prepend` to put a wrapper in front of each memoized method. Even a cache hit went through that wrapper and called `instance_variable_defined?` and `instance_variable_get`.

### Compiling the cache into the method

In Pakiderm 3, `memoize` marks the next definition. When Ruby calls `method_added`, Pakiderm uses Prism to find the original `def` and recompiles it in place. For the stopwatch above, the result is equivalent to writing this by hand (the actual instance variable name is private to Pakiderm):

```ruby
def elapsed_time
  return @elapsed_time if defined?(@elapsed_time)
  @elapsed_time = Time.now - @started_at
end
```

The parsing cost is paid when the class loads, not when you call the method. A cache hit reads the instance variable directly, with no wrapper call. You can compare compiled and handwritten readers with `bundle exec ruby --yjit benchmark/readers.rb`.

The method keeps its visibility and its place in Ruby's lookup order. A module prepended before the definition can still call `super`. A subclass can memoize an override that calls `super`, too: the parent and child store their results separately. No hidden alias is needed. An alias made after memoizing uses the cache; an earlier alias still calls the original method.

### Caveat

An override is a new method: annotate it again if you want it memoized. The old `memoize def` and backslash forms still work, but neither is required. For class methods, put `memoize` above `def self.name`, or `extend Pakiderm` inside `class << self`.

- Choose a parameterless `def` in a Ruby source file. Pakiderm rejects explicit `return`, operator names, aliases, and generated readers such as `attr_reader`. Don't memoize a result that depends on a caller's block.
- Pakiderm preserves source lines, lexical constants, and frozen-string settings. Files that activate refinements with `using`, dynamic class or module paths around the reader, and `class << self` inside a block with unknown `self` aren't supported.
- Custom method-added hooks must call `super` and can see both definitions. To export a module function, use `module_function :name` **after** memoizing; bare `module_function` mode leaves the module-level copy uncached.
- As with handwritten memoization, an exception is not cached, a cache miss cannot write to a frozen receiver, and concurrent first calls are not synchronized.

## Releasing

Update `lib/pakiderm/version.rb`, `Gemfile.lock`, and `CHANGELOG.md` for the release. Commit and push those changes, then wait for CI to pass on `main`.

From a clean, up-to-date `main` with RubyGems push access, run `bin/rake release`. It runs the specs, builds the gem, pushes the `v<version>` tag, and publishes the gem to RubyGems. The tag push triggers the GitHub Release workflow. To check the specs and package without publishing, run `bin/rake spec build` instead.
