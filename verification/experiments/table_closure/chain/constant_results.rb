# frozen_string_literal: true

require_relative "opaque_results"

module Chain
  module ConstantResolution
    attr_reader :paths

    def initialize(table,late)
      super
      @paths = {}
      @unstable = Set.new
      @pending = table.fetch("later",[]).to_set
    end

    def index(root,pins)
      Dir.glob("{app,lib}/**/*.rb",base:root).each do |path|
        tree = Prism.parse_file(File.join(root,path))
        raise "invalid source" unless tree.success?
        record_writes(tree.value)
      end
      super
    end

    def record_writes(tree)
      ResponseRoute.nodes(tree).each do |n|
        if Prism::CallNode===n && %i[const_set remove_const autoload private_constant public_constant].include?(n.name)
          n.arguments&.arguments&.each do |arg|
            @unstable << arg.unescaped if Prism::SymbolNode===arg || Prism::StringNode===arg
          end
        elsif n.type.to_s.match?(/\Aconstant_.*(write|target)_node\z/)
          target = n.respond_to?(:target) ? n.target : n
          @unstable << target.name.to_s
        end
      end
    end

    def resolve_constant(expr,owner)
      text = expr.slice
      return unless text.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      head,*tail = text.delete_prefix("::").split("::")
      return if [head,*tail].any? { |name| @unstable.include?(name) }
      scopes = ["Object"]
      unless text.start_with?("::")
        lexical = @scopes&.fetch(expr,nil)
        return unless lexical && lexical.first==owner
        chain = @modules.dig(owner,"objects")
        return unless chain && chain.include?(owner)
        return if @modules.dig(owner,"class") && !chain.include?("Object")
        scopes = lexical + chain
        scopes << "Object" unless @modules.dig(owner,"class")
      end
      ([head]+tail).each_with_index.reduce(nil) do |parent,(part,i)|
        # Qualified segments require a direct binding. No suffix matching.
        if i.positive?
          scopes = @modules.dig(parent,"objects")
          return unless scopes && scopes.include?(parent)
        end
        return unless scopes.all? { |s| @modules.key?(s) }
        names = scopes.uniq.map { |s| s=="Object" ? part : "#{s}::#{part}" }
        matches = names.select { |name| @shadow.include?(name) }
        return unless matches.one?
        name = matches.first
        return if parent && name!="#{parent}::#{part}"
        return unless @constants.include?(name) && !@pending.include?(name) && @modules.key?(name)
        name
      end
    end

  end

  class ConstantResults < OpaqueResults
    include ConstantResolution

    def eligible?(id)
      @current = id
      @screening = false
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? { |n| Prism::ConstantReadNode===n || Prism::ConstantPathNode===n }
      end
    end

    def seed(expr,key,receiver:false)
      return super unless Prism::ConstantReadNode===expr || Prism::ConstantPathNode===expr
      name = resolve_constant(expr,key.first.delete_prefix("::"))
      (@paths[@current] ||= []) << [expr.slice,name]
      return unless name
      @needs << :constant_result
      "singleton(::#{name})"
    end

    def required_evidence = :constant_result

    def proof(id)
      result = super
      throw :stop,:unused unless @needs.include?(required_evidence)
      result
    end
  end
end
