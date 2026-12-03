# frozen_string_literal: true

require "prism"

module Pakiderm
  module Recompiler
    ParsedFile = Struct.new(:version, :pragma, :definitions, :refinements)

    class << self
      def install(owner, name)
        method = owner.instance_method(name)
        method = method.super_method until method.nil? || method.owner.equal?(owner)
        raise Error, "`#{name}` must be defined on #{owner}" unless method
        raise Error, "cannot memoize an alias: `#{name}`" unless method.original_name == name

        definition = compile(owner, name, method.source_location)
        visibility = if owner.private_method_defined?(name, false)
          :private
        elsif owner.protected_method_defined?(name, false)
          :protected
        else
          :public
        end
        owner.send(:remove_method, name)
        owner.class_eval(&definition)
        owner.send(visibility, name)
      end

      private

      def compile(owner, name, location)
        path, line = location
        raise Error, "`#{name}` is not defined in a source file" unless path && File.file?(path)

        file = parsed(path)
        raise Error, "#{path} activates refinements; cannot recompile `#{name}`" if file.refinements

        node, nesting = file.definitions[[name, line]]
        raise Error, "cannot locate an unambiguous `def #{name}` at #{path}:#{line}" unless node
        raise Error, "unsupported lexical nesting at #{path}:#{line}" unless nesting

        # Reopen the lexical nesting, not just the owner: a Class.new block, for
        # example, gets its constants from the scope around it.
        statements = [*nesting, "proc { #{memoized(owner, node)} }", *nesting.map { "end" }].join("; ")
        TOPLEVEL_BINDING.eval("#{file.pragma}\n#{statements}", path, line - 1)
      rescue SyntaxError => error
        raise Error, "cannot recompile `#{name}` at #{path}:#{line}: #{error.message}"
      end

      def memoized(owner, node)
        name = node.name
        raise Error, "`#{name}` takes arguments" if node.parameters
        if node.body&.breadth_first_search { |child| child.is_a?(Prism::ReturnNode) }
          raise Error, "`#{name}` has an explicit return that could bypass the cache"
        end

        match = /\A([a-z_]\w*)([?!]?)\z/i.match(name)
        raise Error, "unsupported method name: `#{name}`" unless match

        kind = { "?" => "question", "!" => "bang", "" => "reader" }.fetch(match[2])
        prefix = Pakiderm.cache_prefix
        ivar = if prefix.empty?
          kind == "reader" ? "@#{match[1]}" : "@#{match[1]}_#{kind}"
        else
          "@#{prefix}#{owner.object_id}_#{kind}_#{match[1]}"
        end
        guard = "; return #{ivar} if defined?(#{ivar}); #{ivar} = "
        source = node.slice
        start = node.location.start_offset
        split = (node.equal_loc || node.rparen_loc || node.name_loc).end_offset - start
        header = source.byteslice(0, split)
        header = header.delete_suffix("=") if node.equal_loc
        if node.receiver
          # The destination is already the singleton class. Keep any newlines in
          # the receiver so backtraces still point to the original body.
          first = node.receiver.location.start_offset - start
          last = node.operator_loc.end_offset - start
          header = header.byteslice(0, first) + header.byteslice(first...last).gsub(/[^\n]/, " ") + header.byteslice(last..)
        end

        if node.equal_loc
          "#{header}#{guard}(#{source.byteslice(split..)}); end"
        else
          body = source.byteslice(split...(node.end_keyword_loc.start_offset - start))
          "#{header}#{guard}begin#{body}end; end"
        end
      end

      def parsed(path)
        version = [path, File.mtime(path)]
        file = @last_parsed
        return file if file&.version == version

        result = Prism.parse_file(path)
        raise Error, "cannot parse #{path}" unless result.success?

        pragma = result.magic_comments.find { |comment| comment.key == "frozen_string_literal" }
        settings = ["coding: #{result.encoding.name}"]
        settings << "frozen_string_literal: #{pragma.value}" if pragma
        file = ParsedFile.new(version, "# -*- #{settings.join("; ")} -*-", {}, false)
        index(result.value, [], file)
        @last_parsed = file
      end

      def index(node, nesting, file, static_self: true)
        case node
        when Prism::DefNode
          if !node.receiver || node.receiver.is_a?(Prism::SelfNode)
            key = [node.name, node.location.start_line]
            file.definitions[key] = file.definitions.key?(key) ? nil : [node, nesting]
          end
          return
        when Prism::BlockNode, Prism::LambdaNode
          static_self = false
        when Prism::ClassNode, Prism::ModuleNode
          static_self = true
          keyword = node.is_a?(Prism::ClassNode) ? "class" : "module"
          nesting = begin
            nesting + ["#{keyword} #{node.constant_path.full_name}"] if nesting
          rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError
            nil
          end
        when Prism::SingletonClassNode
          nesting = nesting + ["class << self"] if nesting
          nesting = nil unless static_self && node.expression.is_a?(Prism::SelfNode)
        when Prism::CallNode
          file.refinements = true if node.name == :using && (!node.receiver || node.receiver.is_a?(Prism::SelfNode))
        end

        node.compact_child_nodes.each { |child| index(child, nesting, file, static_self:) }
      end
    end
  end
  private_constant :Recompiler
end
