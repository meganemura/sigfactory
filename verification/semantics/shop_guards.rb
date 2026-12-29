# frozen_string_literal: true

require "json"
require_relative "../../lib/sigfactory/core/line_plan_builder"
require_relative "../../lib/sigfactory/core/plan_reader"

# Evaluate guard predicates independently, without bypassing any guard.
module ShopGuards
  extend self
  Reader = Sigfactory::PlanReader
  Core = SigfactoryDerivedCore

  def summarize(plan)
    program = Reader.decode(plan)
    reach = Reader.reach(plan.fetch("reach"))
    sub = Reader.reach(plan.fetch("sub"))
    gamma = plan.fetch("hypotheses")
    global = []
    global << "havoc" if Core.program_has_havoc(program)
    global << "missing premise" unless Core.program_hyps_in(gamma, program)
    answers = Reader.run(plan)
    flags = plan.fetch("queries").zip(answers).map do |query, answer|
      owner = query.fetch("canon")
      reasons = global.dup
      reasons << "Class" if owner == "Class"
      reasons << "reach" unless Core.program_reach_closed(reach, sub, owner, program)
      if plan.fetch("rule") == "result"
        reasons << "alias" unless Core.program_aliases_outside(reach, owner, program)
        body = Core.program_unique_method_body(reach, owner, query.fetch("method"), program)
        reasons << "body" if body.is_a?(Core::None)
      end
      raise "answer with failed guard" if answer && !reasons.empty?
      reasons << "later refusal" if !answer && reasons.empty?
      reasons
    end
    { rule: plan.fetch("rule"), total: answers.size, accepted: answers.compact.size,
      overlapping: flags.flatten.tally, patterns: flags.map { _1.empty? ? "answered" : _1.join(",") }.tally }
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.expand_path("../../test/fixture/shop", __dir__)
  texts = Dir.glob("app/**/*.rb", base: root).sort.to_h { |path| [path, File.read(File.join(root, path))] }
  abort "missing Shop sources" if texts.empty?
  control = ARGV == ["--literal-parent-control"]
  abort "unexpected arguments" unless ARGV.empty? || control
  if control
    path = "app/models/parcel.rb"
    copy = texts.fetch(path).dup
    abort "missing parent expression" unless copy.sub!("class Parcel < Data.define(:weight, :zone)", "class Parcel < Data")
    texts[path] = copy
  end
  [[], %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]].product([false, true]).each do |hypotheses, lines|
    translator = Sigfactory::Semantics::Translator.new(hypotheses:)
    program = translator.translate_files(texts.values)
    builder = lines ? Sigfactory::Semantics::LinePlanBuilder.new(texts) : Sigfactory::Semantics::PlanBuilder.new
    plans = [builder.build_plan(program, hypotheses:), builder.build_result_plan(program, translator:, hypotheses:)]
    puts JSON.generate(control:, hypotheses:, lines:, results: plans.map { ShopGuards.summarize(_1) })
  end
end
