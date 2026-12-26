# frozen_string_literal: true

# Deliberately incomplete checker rows exercise one decision at a time.
# A Ruby return value can refute a decision, but never supplies the row.
require "hegel"
require "stringio"
require_relative "guards"
require_relative "edits"

module Witnesses
  extend Hegel::Syntax::Methods
  P = Sigfactory::Parameters
  R = Sigfactory::Results
  CALLS = {
    "overwrite" => "pack(k: n, **opts)",
    "dynamic" => "pack(k: n, key => s)",
    "shared" => "pack(**opts, k: n); pack(k: n, **opts)",
    "empty" => "pack(k: n, **{})",
    "later" => "pack(k: n, **{}, **opts)",
    "earlier" => "pack(**opts, k: n, **{})",
    "occupied" => "pack(k: n, **{k: s})",
    "position" => "pack(n, *xs, n)"
  }.freeze
  module_function

  def decision(label)
    case label
    when "owner"
      method = R::Method.new(owner: "::Target", name: "x", singleton: false, overloaded: false, declared: false, family: [], library: nil)
      other = R::Variable.new(owner: "::Other", name: "@x", type: "::Integer", reason: nil)
      target = other.with(owner: "::Target", type: nil, reason: "unknown write")
      R.send(:reader, method, "@x", [other, target].to_h { [[_1.owner, _1.name], _1] }).first
    when "arm"
      node = Prism.parse('def get(rows); rows << 1; rows.first ? "a" : 1; end').value.statements.body.first
      row = R::Result.new(path: "a.rb", line: 1, owner: "::Q", name: "get", singleton: false, body: "::Integer", body_text: nil, returns: [])
      "::Integer" if Sigfactory::CalledEnds.stands?(node, row, [], {}, Sigfactory::DeclaredOverloads.new)
    else
      pos = label == "position"
      placed = Sigfactory::PlacedArguments.of(CALLS.fetch(label)).fetch([1, "pack"])
      call = P::Call.new(path: "a.rb", line: 1, name: "pack", kind: "typed", receiver: nil, receiver_type: nil,
                         reached: [], arguments: pos ? [["send", "::Integer"]] * 2 : [], keywords: pos ? {} : {"k" => "::Integer"},
                         spread: pos ? "a splat" : "a keyword splat", placed:)
      params = (pos ? %w[a b] : ["k"]).map { Sigfactory::Facts::Parameter.new(kind: pos ? "req" : "keyreq", name: _1) }
      P.in_place(params, call)[pos ? "b" : "k"]
    end
  end

  def witness(label, n, s)
    case label
    when "owner"
      Class.new { attr_reader :x }.new.instance_eval { @x = s; x }
    when "arm"
      rows = [s]
      rows << 1
      rows.first ? "a" : 1
    else
      setup = label == "position" ? "def pack(a, b, *rest) = b" : "def pack(k:) = k"
      Object.new.instance_eval("#{setup}\nn = #{n}; s = #{s.inspect}; xs = [s]; key = :k; opts = {k: s}; #{CALLS.fetch(label)}")
    end
  end

  def examples
    cases = Set.new
    Hegel.test(seed: 19, test_cases: 120, database: nil, output: StringIO.new) do |tc|
      cases << [tc.draw(sampled_from(CALLS.keys + %w[arm owner])), tc.draw(integers(min_value: 1, max_value: 10)), tc.draw(sampled_from(%w[x y z]))]
    end
    cases
  end
end

STDOUT.sync = true
cases = Witnesses.examples.group_by(&:first)
abort "missing shape" unless (Witnesses::CALLS.keys + %w[arm owner] - cases.keys).empty?
cases.sort.each do |label, samples|
  pid = fork do
    original = Witnesses.decision(label)
    Guards.apply(*EDITS.fetch(label, EDITS.fetch("empty")))
    changed = Witnesses.decision(label)
    failures = [original, changed].map do |type|
      raise type unless [nil, "::Integer"].include?(type)
      samples.count { |args| type && !Witnesses.witness(*args).is_a?(Integer) }
    end
    puts [label, original || "untyped", changed || "untyped", samples.size, *failures].join("\t")
  end
  abort label unless Process.wait2(pid).last.success?
end
