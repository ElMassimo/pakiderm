# frozen_string_literal: true

require "spec_helper"
require "tempfile"

RSpec.describe Pakiderm do
  let(:counter) { Examples::Counter.new }

  it "stores false and nil, separately per receiver and method" do
    2.times do
      expect(counter.empty?).to be(false)
      expect(counter.empty!).to be_nil
    end
    expect(counter.calls).to eq(predicate: 1, bang: 1)
    expect(Examples::Counter.new.empty?).to be(false)
  end

  describe ".cache_prefix=" do
    around do |example|
      original = Pakiderm.cache_prefix
      example.run
    ensure
      Pakiderm.cache_prefix = original
    end

    it "uses the prefix in effect when each method is defined" do
      Pakiderm.cache_prefix = "music_"
      album = Class.new do
        extend Pakiderm
        memoize
        def label = Object.new
      end
      Pakiderm.cache_prefix = ""
      album.class_eval do
        memoize
        def songs = Object.new
        memoize
        def songs? = true
        memoize
        def songs! = nil
      end

      record = album.new
      expect(record.label).to equal(record.label)
      expect(record.instance_variables.map(&:to_s)).to contain_exactly(start_with("@music_"))
      songs = record.songs
      expect(record.songs?).to be(true)
      expect(record.songs!).to be_nil
      expect(record.songs).to equal(songs)
      expect(record.remove_instance_variable(:@songs)).to equal(songs)
      expect(record.songs).not_to equal(songs)
    end

    it "rejects invalid prefixes without changing the default" do
      expect { Pakiderm.cache_prefix = "not-valid" }.to raise_error(ArgumentError)
      expect(Pakiderm.cache_prefix).to eq("pakiderm_")
    end
  end

  it "compiles the cached call to the same instructions as a handwritten reader" do
    skip "requires MRI bytecode" unless defined?(RubyVM::InstructionSequence)
    compiled = Examples::Counter.instance_method(:empty?)
    counter.empty?
    ivar = counter.instance_variables.grep(/pakiderm/).fetch(0)
    reference = Class.new do
      class_eval("def empty?; return #{ivar} if defined?(#{ivar}); #{ivar} = (calls[:predicate] += 1; false); end")
    end

    instructions = ->(method) { RubyVM::InstructionSequence.of(method).to_a.last.grep(Array) }
    expect(instructions.call(compiled)).to eq(instructions.call(reference.instance_method(:empty?)))
  end

  it "keeps lexical constants, frozen literals, visibility and source lines" do
    expect(counter.value).to eq("counter")
    expect(counter.private_methods).to include(:literal)
    expect(counter.send(:literal)).to be_frozen
    expect(counter.protected_methods).to include(:guarded)
    expect(counter.rescued).to equal(counter.rescued)

    path, line = counter.method(:broken).source_location
    2.times do
      expect { counter.broken }.to raise_error("line #{line + 2}") { |error|
        expect(error.backtrace_locations.first).to have_attributes(path: path, lineno: line + 2, base_label: "broken")
      }
    end
    expect(counter.calls[:broken]).to eq(2)
    expect { Examples::Counter.new.freeze.value }.to raise_error(FrozenError)
  end

  it "annotates singleton methods in either class-body spelling" do
    klass = Examples::Counter
    expect(klass.label).to eq(["counter"]).and equal(klass.label)
    path, line = klass.method(:location).source_location
    expect(klass.location).to eq([path, line + 1]).and equal(klass.location)
  end

  it "memoizes local named methods without changing alias dispatch" do
    expect(counter.plain).to equal(counter.plain)
    expect(counter.after).to equal(counter.plain)
    expect(counter.before).not_to equal(counter.before)
    expect(counter.other).to equal(counter.plain)
  end

  it "keeps separate parent and child results, even behind an earlier prepend" do
    child = Examples::Child.new
    expect(Examples::Counter.instance_method(:value).bind_call(child)).to eq("counter")
    2.times { expect(child.value).to eq("around(child(counter))") }
    expect(child.calls).to eq(value: 1, child: 1)
  end

  it "consumes the annotation on the defining class only and cooperates with hooks" do
    parent = Class.new do
      extend Pakiderm
      singleton_class.attr_accessor :seen
      def self.method_added(name)
        (self.seen ||= []) << name
        super
      end
      memoize
    end
    child = Class.new(parent) { def value = Object.new }
    parent.class_eval { def value = Object.new }
    child_object = child.new
    parent_object = parent.new
    expect(child_object.value).not_to equal(child_object.value)
    expect(parent_object.value).to equal(parent_object.value)
    expect(parent.seen).to eq([:value, :value])
    expect(child.seen).to eq([:value])
  end

  it "fails at definition time without replacing the method or annotating the next one" do
    klass = Class.new do
      extend Pakiderm
      def identity(arg) = arg
      alias copy identity
      define_method(:dynamic) { 1 }
      def early
        return 1
      end
    end
    expect { klass.memoize(:identity) }.to raise_error(Pakiderm::Error, /takes arguments/)
    expect { klass.memoize(:early) }.to raise_error(Pakiderm::Error, /explicit return/)
    expect { klass.memoize(:copy) }.to raise_error(Pakiderm::Error, /alias/)
    expect { klass.memoize(:dynamic) }.to raise_error(Pakiderm::Error, /cannot locate/)
    expect { klass.memoize(:to_s) }.to raise_error(Pakiderm::Error, /must be defined on/)
    expect {
      klass.class_eval do
        memoize
        def fails(arg) = arg
      end
    }.to raise_error(Pakiderm::Error, /takes arguments/)
    klass.class_eval { def fine(arg) = arg }
    expect(klass.new.fails(1)).to eq(1)
    expect(klass.new.fine(2)).to eq(2)
  end

  it "keeps a later alias chain outside the compiled cache" do
    klass = Class.new do
      extend Pakiderm
      memoize
      def payload = Object.new

      alias uninstrumented_payload payload
      def payload = [:instrumented, uninstrumented_payload]
    end
    object = klass.new
    value = object.uninstrumented_payload
    expect(object.payload).to eq([:instrumented, value])
    expect(object.payload).not_to equal(object.payload)
  end

  it "can export a compiled module function by name and still accepts the inline DSL" do
    mod = Module.new do
      extend Pakiderm
      memoize def payload = Object.new
      module_function :payload
    end
    expect(mod.payload).to equal(mod.payload)
  end

  it "doesn't reopen the wrong singleton class when a block can change self" do
    expect {
      Class.new do
        class << self
          extend Pakiderm
          memoize
          def nesting = Module.nesting
        end
      end
    }.to raise_error(Pakiderm::Error, /unsupported lexical nesting/)
  end

  it "parses changed source again on reload" do
    Tempfile.create(["reloaded", ".rb"]) do |file|
      source = <<~RUBY
        class Examples::Reloaded
          extend Pakiderm
          memoize
          def value = 1
        end
      RUBY
      File.write(file.path, source)
      load file.path
      expect(Examples::Reloaded.new.value).to eq(1)
      File.write(file.path, source.sub("value = 1", "value = 2"))
      later = File.mtime(file.path) + 1
      File.utime(later, later, file.path)
      load file.path
      expect(Examples::Reloaded.new.value).to eq(2)
    end
  end

  it "refuses to lose lexical refinements" do
    Tempfile.create(["refined", ".rb"]) do |file|
      file.write(<<~RUBY)
        module Examples::Refinement
          refine(String) { def shout = upcase }
        end
        self.using Examples::Refinement
        Class.new do
          extend Pakiderm
          memoize
          def greeting = "hello".shout
        end
      RUBY
      file.close
      expect { load file.path }.to raise_error(Pakiderm::Error, /activates refinements/)
    end
  end
end
