# frozen_string_literal: true

require_relative "pakiderm/recompiler"
require_relative "pakiderm/version"

module Pakiderm
  Error = Class.new(StandardError)

  @cache_prefix = "pakiderm_"

  class << self
    attr_reader :cache_prefix

    def cache_prefix=(prefix)
      unless prefix.is_a?(String) && /\A(?:[a-zA-Z_]\w*)?\z/.match?(prefix)
        raise ArgumentError, "cache_prefix must be an identifier prefix or an empty string"
      end
      @cache_prefix = prefix.dup.freeze
    end
  end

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
    install_pending_memo(self, name)
    super
  end

  def singleton_method_added(name)
    install_pending_memo(singleton_class, name)
    super
  end

  def install_pending_memo(owner, name)
    return unless @_pakiderm_pending

    @_pakiderm_pending = false
    Recompiler.install(owner, name)
  end

  # Ruby reports a definition inside `class << self` to the attached object's
  # singleton_method_added, not to the singleton class's method_added.
  def self.extended(owner)
    owner.include(SingletonDefinitions) if owner.singleton_class?
  end

  module SingletonDefinitions
    private

    def singleton_method_added(name)
      singleton_class.send(:install_pending_memo, singleton_class, name)
      super
    end
  end
  private_constant :SingletonDefinitions
end
