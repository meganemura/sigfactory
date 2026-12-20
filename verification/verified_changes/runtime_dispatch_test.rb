# frozen_string_literal: true

require "minitest/autorun"
require_relative "runtime_dispatch"
require_relative "rails_probe"

class RuntimeDispatchTest < Minitest::Test
  Guard = VerifiedChanges::RuntimeDispatch

  def title(value)
    value.to_s.strip.gsub(/!$/, "").gsub(/x/, "")
  end

  def test_direct_producer_only
    Dir.mktmpdir do |dir|
      path = File.join(dir, "story.rb")
      row = { edge: { caller: :normalize, callee: :label=, line: 1, producer: "Array#join", returned: 8, argument: 8 } }
      File.write(path, "def normalize; self.label = parts.join; end")
      assert_equal "⟨⟨[.body 6], 0⟩, 8, 8⟩", Guard.edge(row, path)
      File.write(path, "def normalize; self.label = parts.join.dup; end")
      assert_raises(RuntimeError) { Guard.edge(row, path) }
    end
  end

  def test_receiver_extension_and_redefinition
    text = +" test!"
    text.extend(Module.new)
    row = RailsProbe.observe(method(:title), text)
    assert_equal %w[0,1 0,2 4 4], row[:events].map { _1[:slots] }
    def text.strip = self
    row = RailsProbe.observe(method(:title), text)
    refute_equal %w[1 2 4 4], row[:events].map { _1[:slots] }
  end

  def observation(ids, edited)
    names = ["to_s", "strip", edited ? "gsub!" : "gsub", "gsub"]
    events = names.zip(ids).map { |name, id| { line: 10, selector: name, slots: id } }
    { ruby: RUBY_VERSION, rails: "test", rows: { :title= => { file: "story.rb", events: events } } }
  end

  def test_guard_and_missing_calls
    site = { method: :title=, file: "story.rb", line: 10 }
    report = { ruby: RUBY_VERSION, sites: [site], reference_prefixes: { punctuationEnd: %w[1 2 4 5] } }
    before = observation(%w[1 2 4 4], false)
    after = observation(%w[1 2 5 4], true)
    assert_equal "reusable", Guard.verify(report, before, after).first[:status]
    after[:rows][:title=][:events][2][:slots] = "0,5"
    assert_equal "invalidated", Guard.verify(report, before, after).first[:status]
    before[:rows][:title=][:events].delete_at(2)
    assert_nil Guard.observe(site, before[:rows][:title=], false)
  end
end
