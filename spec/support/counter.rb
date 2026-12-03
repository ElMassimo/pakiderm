# frozen_string_literal: true

module Examples
  LABEL = "counter"

  class Counter
    extend Pakiderm

    attr_reader :calls

    def initialize
      @calls = Hash.new(0)
    end

    memoize
    def value
      calls[:value] += 1
      LABEL
    end

    memoize
    def empty? = (calls[:predicate] += 1; false)

    memoize
    def empty! = (calls[:bang] += 1; nil)

    def plain = Object.new
    alias before plain
    def other = plain
    memoize :plain, :other
    alias after plain

    memoize
    private def literal = "string"

    protected

    memoize
    def guarded = :guarded

    public

    memoize
    def broken
      calls[:broken] += 1
      raise "line #{__LINE__}"
    end

    memoize
    def rescued
      raise
    rescue RuntimeError
      Object.new
    end

    memoize
    def self.label = [LABEL]

    class << self
      extend Pakiderm

      memoize
      def location =
        [__FILE__, __LINE__]
    end
  end

  module Around
    def value = "around(#{super})"
  end

  class Child < Counter
    prepend Around

    memoize
    def value
      calls[:child] += 1
      "child(#{super})"
    end
  end
end
