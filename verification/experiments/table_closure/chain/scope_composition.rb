# frozen_string_literal: true

require_relative "scope_joint"

module Chain
  class ScopeComposition < ScopeJoint
    def self.single(stmts)
      stmts.body.first if stmts.is_a?(Prism::StatementsNode) && stmts.body.one?
    end

    def self.plain?(node)
      node.is_a?(Prism::CallNode) && !node.block && !node.safe_navigation? && !node.arguments
    end

    def self.parts(methods, entry)
      guards = methods.select { _1.name == entry }
      return unless guards.one?
      branch = single(guards.first.body)
      return unless branch.is_a?(Prism::IfNode) && branch.subsequent.is_a?(Prism::ElseNode)
      left = single(branch.statements)
      right = single(branch.subsequent.statements)
      return unless [left, right].all? { plain?(_1) && !_1.receiver }
      helpers = methods.select { _1.name == left.name }
      return unless helpers.one?
      tail = single(helpers.first.body)
      return unless plain?(tail) && tail.name == :distinct
      union = tail.receiver
      return unless union.is_a?(Prism::CallNode) && union.name == :or && !union.block && !union.safe_navigation?
      args = union.arguments&.arguments
      return unless args&.one? && plain?(args.first) && !args.first.receiver && args.first.name == right.name
      reader = union.receiver
      return unless plain?(reader) && reader.receiver.is_a?(Prism::LocalVariableReadNode)
      return if [guards.first, helpers.first].any? { |m| ResponseRoute.nodes(m).any? { _1.is_a?(Prism::ReturnNode) } }
      [left.name, right.name, reader.name]
    end

    def self.composed?(tree, producer, modules)
      name = producer.receiver.slice
      _, owner, = FieldLookup.first(modules, [name, true, producer.name.to_s])
      return unless owner && owner.first.end_with?("::ClassMethods")
      mod = owner.first.delete_prefix("::").delete_suffix("::ClassMethods")
      bodies = tree.statements.body.grep(Prism::ModuleNode).select { _1.constant_path.slice == mod }
      return unless bodies.one? && bodies.first.body.is_a?(Prism::StatementsNode)
      blocks = bodies.first.body.body.grep(Prism::CallNode).select { !_1.receiver && _1.name == :class_methods }
      return unless blocks.one? && blocks.first.block.is_a?(Prism::BlockNode)
      body = blocks.first.block.body
      return unless body.is_a?(Prism::StatementsNode)
      helper, filter, reader = parts(body.body.grep(Prism::DefNode), producer.name)
      return unless helper && reader
      lookup = Relation.new(modules)
      return unless lookup.lookup(modules.dig(name, "itself"), helper.to_s) == mod + "::ClassMethods"
      return unless filter.to_s.match?(/\A[a-z_]\w*\z/)
      base = modules.dig("#{name}::ActiveRecord_Relation", "objects")
      return unless ScopeJoint.classify_scope(tree, name, filter.to_s, modules, lookup, base) == :filter
      proxy = modules.dig("#{name}::ActiveRecord_Associations_CollectionProxy", "objects")
      rel = modules.dig("#{name}::ActiveRecord_AssociationRelation", "objects")
      lookup.lookup(proxy, "or") == "ActiveRecord::Associations::CollectionProxy" &&
        lookup.lookup(rel, "or") == "ActiveRecord::QueryMethods" &&
        lookup.lookup(rel, "distinct") == "ActiveRecord::QueryMethods" &&
        lookup.lookup(rel, "find") == "ActiveRecord::FinderMethods"
    end

    def self.scope_kind(tree, producer, modules)
      kind = super
      kind == :custom && composed?(tree, producer, modules) ? :composed : kind
    end
  end
end
if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p Chain::ScopeComposition.trial(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules, inventory(project))
  end
end
