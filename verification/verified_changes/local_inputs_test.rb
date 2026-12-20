# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_inputs"

class LocalInputsTest < Minitest::Test
  Inputs = VerifiedChanges::LocalInputs

  def scan(body)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample.rb")
      File.write(path, "def run(flag, parts, other)\n#{body}\nend")
      Inputs.new.scan(path)
    end
  end

  def test_all_paths_and_overwrites
    rows = scan(<<~CODE)
      x = parts.join
      copy = x
      x = nil
      deliver(x, copy)
      x = other.strip
      if flag
        x = parts.join
      end
      deliver(x)
      y = flag ? parts.join : other.strip
      @out = deliver(1, y)
      unless flag
        x = nil
      else
        deliver(x)
      end
      deliver(x)
      x = other.gsub(/x/, "")
      deliver(x)
    CODE
    assert_equal [[:copy, 1], [:x, 0], [:y, 1], [:x, 0], [:x, 0]], rows.map { _1.values_at(:local, :position) }
    assert_includes rows[1][:flow], ".branch"
    Inputs.verify(rows)
    bad = rows.first.merge(flow: "(.branch (.store .entry 6) (.store (.store .entry 6) 0))")
    assert_raises(RuntimeError) { Inputs.verify([bad]) }
  end

  def test_unconfirmed_paths
    [
      "x = parts.join if flag",
      "x = parts.join; x = other if flag",
      "x = parts.join; x ||= other",
      "x = parts.join; x, y = other",
      "x = parts.join; while flag; x = nil; end",
      "x = parts.join; parts.each { x = nil }",
      "x = parts.join; binding.local_variable_set(:x, 1)",
      "x = parts.join; deliver(x = nil, x)",
      "x = Rails.public_path.join('a')",
      "x = other.gsub(/x/)"
    ].each { |body| assert_empty scan("#{body}; deliver(x)"), body }
  end
end
