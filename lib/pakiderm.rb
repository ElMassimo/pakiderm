# frozen_string_literal: true

require_relative "pakiderm/recompiler"

module Pakiderm
  Error = Class.new(StandardError)

  def memoize(*names)
    if names.empty?
      @_pakiderm_pending = true
    else
      names.each { |name| Recompiler.install(self, name.to_sym) }
    end
    names.last
  end

  private

  def method_added(name)
    if @_pakiderm_pending
      @_pakiderm_pending = false
      Recompiler.install(self, name)
    end
    super
  end

  def singleton_method_added(name)
    if @_pakiderm_pending
      @_pakiderm_pending = false
      Recompiler.install(singleton_class, name)
    end
    super
  end

  # Ruby reports a definition inside `class << self` to the attached object's
  # singleton_method_added, not to the singleton class's method_added.
  def self.extended(owner)
    owner.include(SingletonDefinitions) if owner.singleton_class?
  end

  module SingletonDefinitions
    private

    def singleton_method_added(name)
      eigenclass = singleton_class
      if eigenclass.instance_variable_get(:@_pakiderm_pending)
        eigenclass.instance_variable_set(:@_pakiderm_pending, false)
        Recompiler.install(eigenclass, name)
      end
      super
    end
  end
  private_constant :SingletonDefinitions
end
