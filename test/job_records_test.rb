# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/rails/job_records"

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

  TEST = "class PackTest\n  def setup\n    @job = PackJob.new\n  end\n\n  def test_pack\n    def @job.ready? = true\n    @job.perform(1)\n    PackJob.new.perform(2)\n  end\nend\n"

  def test_a_job_that_only_gets_perform
    assert_equal Set[["test/a.rb", 3], ["test/a.rb", 9]], Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST })
    ["    @job.perform_now\n", "    run(@job)\n", "    @job.enqueue\n", "    @job ||= 1\n", "    instance_variable_get(:@job)\n", "    @job, b = 1, 2\n", "    @job\n"].each do |line|
      assert_equal Set[["test/a.rb", 10]], Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST.sub("    @job.perform(1)\n", "    @job.perform(1)\n#{line}") }), line
    end
    assert_equal Set[["test/a.rb", 9]], Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST, "test/b.rb" => "class B\n  def job = @job\nend\n" })
    assert_equal Set[["test/a.rb", 3]], Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST.sub("PackJob.new.perform(2)", "PackJob.new.perform_now") })
    assert_equal Set[["test/a.rb", 3]], Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST.sub("PackJob.new.perform(2)", "[PackJob.new.perform(2), PackJob.new]") })
  end

  # A job that puts itself in the queue again runs the block with no
  # argument.
  def test_a_job_that_runs_itself_again
    ["def perform(a) = retry_job(wait: 1)", "def perform(a) = enqueue(wait: 1)", "def perform(a) = self.perform_now"].each do |line|
      assert_empty Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST, "app/jobs/pack_job.rb" => "class PackJob\n  #{line}\nend\n" }), line
    end
    refute_empty Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST, "lib/a.rake" => "# é before we enqueue a ton\ntask(:a) { 1 }\n" })
    refute_empty Sigfactory::JobRecords.performed_alone({ "test/a.rb" => TEST, "app/models/a.rb" => "PackJob.new(1).enqueue\nPackJob.perform_now(1)\n" })
  end

  private

  def scan(text) = Sigfactory::JobRecords.scan(text)
end
