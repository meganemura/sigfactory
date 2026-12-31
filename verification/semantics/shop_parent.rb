# frozen_string_literal: true

require_relative "compare_derived"

# One fixture-specific hypothesis. It assumes the parent expression
# resolves to a fresh external class with no unmodelled effects on the
# queried types, dispatch or reach tables. The ordinary checker refuses it.
module ShopParent
  extend self
  PATH = "app/models/parcel.rb"
  EXPRESSION = "Data.define(:weight, :zone)"
  BASE = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated].freeze

  def plans(texts, base: BASE)
    files = texts.keys.sort
    tree = Sigfactory::Trees.parse(texts.fetch(PATH))
    raise "invalid Parcel source" unless tree.success?
    body = tree.value.statements.body
    raise "unexpected Parcel definition" unless body.one? && body.first.is_a?(Prism::ClassNode)
    parent = body.first.superclass
    raise "unexpected parent" unless body.first.constant_path.slice == "Parcel" &&
      parent.is_a?(Prism::CallNode) && parent.slice == EXPRESSION

    local = parent.location.start_line
    line = files.take_while { _1 != PATH }.sum { texts.fetch(_1).count("\n") + 1 } + local
    translator = Sigfactory::Semantics::Translator.new(hypotheses: base)
    program = translator.translate_files(files.map { texts.fetch(_1) })
    selected, others = program.havocs.partition { _1.reason == "unresolved_superclass" && _1.line == line }
    owners = program.classes.select { _1.superclass == EXPRESSION }
    raise "ambiguous parent" unless selected.one? && owners.one? && owners.first.name == "Parcel"

    premise = "H_external_parent_frame_and_reach:#{PATH}:#{local}"
    step = Sigfactory::Semantics::Ext.new(hyps: [premise], recv: nil, args: [], blk: nil)
    conditional = program.with(havocs: others, top_level: program.top_level + [step])
    builder = Sigfactory::Semantics::LinePlanBuilder.new(texts)
    [builder.build_plan(conditional, hypotheses: base + [premise]),
     builder.build_result_plan(conditional, hypotheses: base + [premise], translator:)].map do |plan|
      missing = plan.merge("hypotheses" => plan.fetch("hypotheses") - [premise])
      raise "accepted without parent contract" if Sigfactory::PlanReader.run(missing).any?
      [plan, missing]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.expand_path("../../test/fixture/shop", __dir__)
  texts = Dir.glob("app/**/*.rb", base: root).to_h { |path| [path, File.read(File.join(root, path))] }
  pairs = ShopParent.plans(texts)
  CompareDerived.compare("Conditional Shop parent", pairs.map(&:first))
  CompareDerived.compare("Missing parent premise", pairs.map(&:last))
  # Removing a name here tests only the generated checker's use of
  # gamma. Names used to build the translation may still be required.
  controls = pairs.flat_map do |plan, _|
    plan.fetch("hypotheses").map do |name|
      reduced = plan.merge("hypotheses" => plan.fetch("hypotheses") - [name])
      puts JSON.generate(rule: plan.fetch("rule"), removed: name,
        answers_left: Sigfactory::PlanReader.run(reduced).compact.size)
      reduced
    end
  end
  CompareDerived.compare("Single premise removals", controls)
  rebuilt = [[], ["H_lib_ivar_frame"]].flat_map do |base|
    plans = ShopParent.plans(texts, base: base).map(&:first)
    puts JSON.generate(retranslated: base, line_counts: plans.map { |plan|
      plan.fetch("hypotheses").count { _1.start_with?("H_line_preserves_types:") }
    }, accepted: plans.map { Sigfactory::PlanReader.run(_1).compact.size })
    plans
  end
  CompareDerived.compare("Retranslated Shop", rebuilt)
  pairs.each do |plan, _|
    answers = Sigfactory::PlanReader.run(plan)
    puts JSON.generate(rule: plan.fetch("rule"), hypotheses: plan.fetch("hypotheses"),
      answers: plan.fetch("queries").zip(answers).select { |_, result| result })
  end
end
