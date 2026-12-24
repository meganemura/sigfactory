# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/job_records"

# Which blocks of around_perform put a record in the place of an id. The
# types that perform gets from one are in performed_late_test.rb.
class JobRecordsTest < Minitest::Test
  BLOCK = <<~RUBY
    class CrateJob < ApplicationJob
      around_perform do |job, block|
        crate_or_id = job.arguments[0]
        crate = if crate_or_id.is_a?(Integer)
          Crate.find(crate_or_id)
        else
          crate_or_id
        end
        job.arguments[0] = crate
        Trace.add(crate: crate.id)
        block.call
      end
    end
  RUBY

  def test_the_block_is_read
    assert_equal [Sigfactory::JobRecords::Swap.new(line: 2, written: 9, at: 0, id: "::Integer", model: "Crate")], scan(BLOCK)
    short = "class CrateJob\n  around_perform do |job, block|\n    a = job.arguments[1]\n    b = a.is_a?(::String) ? Shop::Crate.find(a) : a\n    job.arguments[1] = b\n    block.call\n  end\nend\n"
    assert_equal [Sigfactory::JobRecords::Swap.new(line: 2, written: 5, at: 1, id: "::String", model: "Shop::Crate")], scan(short)
  end

  # Each change makes the value of the argument, or whether the write runs
  # before perform, unknown.
  CHANGES = {
    "around_perform do" => ["around_perform(if: :big?) do", "before_perform do", "around_perform(prepend: true) do", "around_enqueue do", "ActiveJob::Base.around_perform do"],
    "|job, block|" => ["|job|", "|job, *block|", "|job, block, more|", "|(job, other), block|", "|job, block; crate|", "|job, block = nil|"],
    "crate_or_id = job.arguments[0]\n" => ["crate_or_id = job.arguments[1]\n", "crate_or_id = job.arguments.first\n", "crate_or_id = other.arguments[0]\n", "crate_or_id = job.arguments[at]\n",
                                          "crate_or_id ||= job.arguments[0]\n", "crate_or_id = job.arguments[0]\n    crate_or_id = 1 if crate_or_id.nil?\n", "crate_or_id = job.arguments[0]\n    block.call if crate_or_id\n",
                                          "crate_or_id = job.arguments[0]\n    run(block)\n", "crate_or_id = job.arguments[0]\n    job = Other.new\n", "crate_or_id = job.arguments[0]\n    fold(crate_or_id)\n",
                                          "crate_or_id = job.arguments[0]\n    binding.local_variable_set(:crate_or_id, 1)\n", "crate_or_id = job.arguments[0]\n    each { |crate| crate }\n"],
    "is_a?(Integer)" => ["is_a?(Numeric)", "is_a?(Array)", "instance_of?(Integer)", "nil?", "is_a?(kind)"],
    "      Crate.find(crate_or_id)\n" => ["      Crate.find_by(id: crate_or_id)\n", "      Crate.find(crate_or_id, 2)\n", "      Crate.find(*crate_or_id)\n", "      Crate.find(1)\n", "      crates.find(crate_or_id)\n",
                                        "      Crate.find(crate_or_id) { 1 }\n", "      Crate&.find(crate_or_id).size\n", "      warn 1\n      Crate.find(crate_or_id)\n"],
    "    else\n      crate_or_id\n" => ["", "    else\n      crate_or_id.to_s\n", "    elsif crate_or_id\n      crate_or_id\n    else\n      crate_or_id\n", "    else\n      nil\n"],
    "    job.arguments[0] = crate\n" => ["    job.arguments[0] = crate if crate\n", "    job.arguments[0] ||= crate\n", "    job.arguments[1] = crate\n", "    job.arguments[0] = crate.dup\n", "    job.arguments[-1] = crate\n",
                                         "    job.arguments[0] = crate\n    crate = 1\n", "    crate = 1\n    job.arguments[0] = crate\n", "    block.call\n    job.arguments[0] = crate\n",
                                         "    job.arguments[0] = crate\n    job.arguments[0] = crate\n", "    [1].each { job.arguments[0] = crate }\n", "    later { job.arguments[0] = crate }\n"],
    "    block.call\n" => ["    block.call\n  rescue StandardError\n    nil\n"],
    "class CrateJob < ApplicationJob\n" => ["module CrateJob\n", "Class.new(ApplicationJob) do\n"]
  }.freeze

  def test_what_the_text_does_not_settle_is_left_out
    CHANGES.each do |part, all|
      assert_includes BLOCK, part
      all.each { |other| assert_empty scan(BLOCK.sub(part, other)), other }
    end
  end

  def test_a_block_under_a_condition_is_left_out
    assert_empty scan(BLOCK.sub("  around_perform do", "  if ready\n  around_perform do").sub(/end\n\z/, "end\nend\n"))
    assert_empty scan("around_perform(")
  end

  private

  def scan(text) = Sigfactory::JobRecords.scan(text)
end
