# frozen_string_literal: true

require "benchmark"
require_relative "../lib/pakiderm"

class Handwritten
  def value
    return @value if defined?(@value)
    @value = 42
  end
end

class Compiled
  extend Pakiderm

  memoize
  def value = 42
end

iterations = 2_000_000
puts RUBY_DESCRIPTION
Benchmark.bmbm do |bench|
  [Handwritten, Compiled].each do |klass|
    object = klass.new
    object.value
    bench.report("#{klass} cached") { iterations.times { object.value } }
    bench.report("#{klass} allocate + first call") { iterations.times { klass.new.value } }
  end
end
