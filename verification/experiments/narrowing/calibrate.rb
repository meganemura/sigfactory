# frozen_string_literal: true

# Synthetic checker answers isolate the decision stage. The Ruby expressions
# supply witnesses only. They are never used as inputs to the rules.
require "sigfactory"
require "hegel"
require "rbs/test"
require "stringio"
require_relative "guards"
require_relative "edits"

module Calibration
  extend Hegel::Syntax::Methods
  R = Sigfactory::Results
  P = Sigfactory::Parameters
  BASE = { path: "sample.rb", line: 1, owner: "::Q", singleton: false }.freeze
  METHOD = R::Method.new(owner: "::Q", name: "get", singleton: false, overloaded: false, declared: false, family: [], library: nil)
  BODY = R::Result.new(**BASE, name: "get", body: "::Integer", body_text: "1", returns: [])
  WRITE = R::Assignment.new(**BASE, name: "@x", type: "::Integer", within: "set")
  CALL = P::Call.new(path: "sample.rb", line: 1, name: "get", kind: "typed", receiver: nil, receiver_type: nil,
                     reached: ["::Q#get"], arguments: [["int", "::Integer"]], keywords: {}, spread: nil)
  module_function

  def decision(label)
    case label
    when "return_unknown"
      R.decide([METHOD], [BODY.with(returns: ["untyped"])]).first.type
    when "reopen"
      R.decide([METHOD], [BODY, BODY.with(line: 2, body: "::String")]).first.type
    when "local"
      R.decide([METHOD], [BODY.with(body_text: "v")], unfollowed: ["sample.rb:1"]).first.type
    when "memo"
      R.decide([METHOD], [BODY.with(body_text: "@x ||= 1", body: "untyped")]).first.type
    when "nil"
      R.variables([WRITE]).first.type
    when "assignment"
      R.variables([WRITE, WRITE.with(type: "untyped", line: 2)]).first.type
    when "default", "argument"
      default = label == "default"
      param = Sigfactory::Facts::Parameter.new(kind: default ? "opt" : "req", name: "x")
      method = P::Method.new(owner: "::Q", name: "get", parameters: [param], callers: ["::Q"], open: nil)
      other = CALL.with(line: 2, arguments: default ? [] : [["send", "untyped"]])
      P.send(:types, method, [CALL, other]).first.last.first
    end
  end

  def witness(label, n, text)
    case label
    when "return_unknown" then "def get(x); return x if x; #{n}; end; get(#{text})"
    when "reopen" then "def get = #{n}\ndef get = #{text}\nget"
    when "local" then "v = #{n}; 1.times { v = #{text} }; v"
    when "memo" then "@x = #{text}; @x ||= #{n}"
    when "nil" then "def set; @x = #{n}; end; @x"
    when "assignment" then "def set(x); @x = #{n}; @x = x; end; set(#{text}); @x"
    when "default" then "def get(x = #{text}) = x\nget(#{n}); get"
    when "argument" then "def get(x) = x\nget(#{n}); get(#{text})"
    end
  end

  def samples
    examples = Set.new
    Hegel.test(seed: 73, test_cases: 16, database: nil, output: StringIO.new) do |tc|
      examples << [tc.draw(integers(min_value: 1, max_value: 30)), tc.draw(sampled_from(%w[a b c])).inspect]
    end
    examples
  end
end

env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
checker = RBS::Test::TypeCheck.new(self_class: Object, builder: RBS::DefinitionBuilder.new(env: env), sample_size: 100, unchecked_classes: [])
examples = Calibration.samples
STDOUT.sync = true
%w[return_unknown reopen local memo argument default assignment nil].each do |label|
  pid = fork do
    base = Calibration.decision(label)
    Guards.apply(*EDITS.fetch(label))
    changed = Calibration.decision(label)
    failures = [base, changed].map do |type|
      examples.count do |n, text|
        value = Object.new.instance_eval(Calibration.witness(label, n, text))
        type && !checker.value(value, RBS::Parser.parse_type(type, require_eof: true))
      end
    end
    puts [label, base || "untyped", changed || "untyped", examples.size, *failures].join("\t")
  end
  abort label unless Process.wait2(pid).last.success?
end
