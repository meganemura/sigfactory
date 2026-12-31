# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

module LiteralDispatch
  module_function

  def tag(body)
    while body.fetch("tag") == "seq"
      items = body.fetch("exprs")
      return unless items.one?

      body = items.first
    end
    return unless body.fetch("tag") == "lit"

    type = body.fetch("ty")
    type if %w[nil bool int str sym].include?(type)
  end

  # A source inventory only. Same-name definitions can have different owners.
  def source_kind(definitions, name)
    matches = definitions.fetch(name.to_sym, [])
    kinds = matches.map do |node|
      body = node.body
      next :other unless Prism::StatementsNode === body && body.body.one?

      case body.body.first
      when Prism::InterpolatedStringNode then :interpolated
      when Prism::StringNode, Prism::IntegerNode, Prism::SymbolNode, Prism::NilNode,
           Prism::TrueNode, Prism::FalseNode then :literal
      else :other
      end
    end
    kinds.uniq.one? ? kinds.first : :ambiguous
  end

  def candidates(plan)
    classes = plan.fetch("program").fetch("classes")
    reach = plan.fetch("reach")
    plan.fetch("queries").filter_map do |query|
      owner, name = query.values_at("canon", "method")
      tags = classes.flat_map do |cls|
        next [] unless reach.fetch(owner, [owner]).include?(cls.fetch("name"))

        cls.fetch("methods").select { |md| md.fetch("name") == name }.map { |md| tag(md.fetch("body")) }
      end
      next if tags.empty? || tags.include?(nil)

      [query, tags]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
  checker = Sigfactory::Semantics::IvarChecker.new
  counts = Hash.new(0)
  plans = []
  Dir["lib/**/*.rb"].sort.each do |path|
    translator = Sigfactory::Semantics::Translator.new(hypotheses: gamma)
    program = translator.translate_files([File.read(path)])
    group = program.havocs.empty? ? :ordinary : :havoc
    plan = checker.build_result_plan(program, hypotheses: gamma, translator: translator)
    counts[[group, :files]] += 1
    counts[[group, :queries]] += plan.fetch("queries").size
    pairs = LiteralDispatch.candidates(plan)
    next if pairs.empty?

    nodes = [Prism.parse_file(path).value]
    nodes.each { |node| nodes.concat(node.compact_child_nodes) }
    definitions = nodes.grep(Prism::DefNode).group_by(&:name)
    plans << plan.merge("id" => "#{group}-#{plans.size}", "queries" => pairs.map(&:first))
    pairs.each do |query, tags|
      counts[[group, :candidates]] += 1
      counts[[group, LiteralDispatch.source_kind(definitions, query.fetch("method"))]] += 1
      counts[[group, :multiple]] += 1 if tags.size > 1
    end
  end
  unless plans.empty?
    checked = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans)
    checked.fetch("plans").each do |result|
      group = result.fetch("id").split("-").first.to_sym
      counts[[group, :lean_typed]] += result.fetch("results").count { |row| row.fetch("types") }
    end
  end
  counts.each { |key, n| p [key, n] }
end
