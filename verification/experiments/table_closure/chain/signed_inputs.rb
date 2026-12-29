# frozen_string_literal: true

require "rbs"
require_relative "cohort_curve"

module Chain
  class SignedInputs
    def initialize
      @returns = Hash.new { |h,k| h[k] = [] }
    end

    def read(declarations, namespace = "")
      declarations.each do |decl|
        case decl
        when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
          name = decl.name.to_s
          read(decl.members, name.start_with?("::") ? name : "#{namespace}::#{name}")
        when RBS::AST::Members::MethodDefinition
          modes = decl.kind == :singleton_instance ? [false, true] : [decl.kind == :singleton]
          modes.each do |mode|
            entries = @returns[[namespace, mode, decl.name.to_s]]
            entries << nil if decl.overloading?
            decl.overloads.each { entries << _1.method_type.type.return_type }
          end
        end
      end
    end

    def concrete?(type)
      case type
      when RBS::Types::ClassInstance
        !%w[Object BasicObject].include?(type.name.name.to_s) && type.args.all? { concrete?(_1) }
      when RBS::Types::Union
        type.types.all? { concrete?(_1) }
      when RBS::Types::Optional
        concrete?(type.type)
      when RBS::Types::Bases::Bool, RBS::Types::Bases::Nil, RBS::Types::Literal
        true
      else
        false
      end
    end

    def signed?(owner)
      entries = @returns[owner]
      !entries.empty? && entries.all? { concrete?(_1) }
    end

    def self.load(dir)
      index = new
      Dir[File.join(dir, "{core,stdlib}/**/*.rbs")].sort.each do |path|
        index.read(RBS::Parser.parse_signature(File.read(path)).last)
      end
      index
    end

    def classify(run, project)
      graph, missing, ids, mapping = run
      entries = JSON.parse(File.read(File.join(project, ".sigfactory/cache/declarations.json"))).fetch("entries")
      copy, _, _, extra = ExternalInputs.expand(graph, missing, ids, mapping)
      classes = mapping.values.group_by { _1[1] }
      kinds = extra.to_h do |token|
        owner = JSON.parse(token.delete_prefix("external:")).first
        name, singleton, method = owner
        members = entries.dig(name.delete_prefix("::"), "members") || []
        declared = members.include?([singleton ? "singleton" : "instance", method])
        kind = if declared && signed?(owner)
                 :signature
               elsif classes.fetch(owner).all? { _1.first == :gem }
                 :gem_source
               else
                 :unresolved
               end
        [token, kind]
      end
      [copy, missing, ids, kinds]
    end
  end
end

module Chain
  class SignedInputs
    def self.trial(data, projects)
      modified = data.map do |graph, missing, ids, kinds|
        graph.rows.keys.each do |token|
          next unless kinds[token] == :signature
          graph.rows[token] = []
          graph.add(token, :contract, literal: :available, requires: %i[signature_valid dispatch])
        end
        [graph, missing, ids, kinds.reject { |_, kind| kind == :signature }.keys.to_set]
      end
      warn data.flat_map { |_,_,_,kinds| kinds.values }.tally.inspect
      CohortCurve.measure(modified, projects, expanded: true)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  index = Chain::SignedInputs.load(ARGV.shift)
  pairs = ARGV.each_slice(2).to_a
  data = pairs.map { |root, project| index.classify(Chain::ExternalInputs.load(root, project), project) }
  Chain::SignedInputs.trial(data, pairs.map(&:last))
end
