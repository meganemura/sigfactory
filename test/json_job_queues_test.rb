# frozen_string_literal: true

require "test_helper"

# Tests for Sigfactory::JsonJobQueues: recognizing closed JSON-backed job
# queues, converting argument types across the JSON round-trip, and refusing
# queues whose contract may be broken.
class JsonJobQueuesTest < Minitest::Test
  PROBLEM = <<~RUBY
    require "json"

    class JobQueue
      def initialize = @jobs = []

      def push(job, *arguments) = @jobs << JSON.generate([job.name, *arguments])

      def work
        @jobs.each do |text|
          name, *arguments = JSON.parse(text)
          Object.const_get(name).new(*arguments)
        end
      end
    end

    class ReceiptJob
      def initialize(number) = @number = number
    end

    queue = JobQueue.new
    queue.push(ReceiptJob, 7)
    queue.work
  RUBY

  def test_finds_closed_queue_and_site_without_hardcoded_names
    source = PROBLEM
      .gsub("JobQueue", "LaterBox")
      .gsub("push", "enqueue")
      .gsub("work", "drain")
      .gsub("@jobs", "@items")
      .gsub("ReceiptJob", "MailTask")

    result = Sigfactory::JsonJobQueues.find({ "lib/app.rb" => source })
    assert_equal 1, result.queues.size
    queue = result.queues.fetch(0)
    assert_equal "LaterBox", queue.owner
    assert_equal "enqueue", queue.push
    assert_equal "drain", queue.work
    assert_equal :@items, queue.ivar
    assert_equal 1, result.sites.size
    assert_equal "MailTask", result.sites.fetch(0).klass
  end

  def test_roundtrip_type_conversions
    assert_equal "::Integer", Sigfactory::JsonJobQueues.roundtrip_type("::Integer")
    assert_equal "::Float", Sigfactory::JsonJobQueues.roundtrip_type("::Float")
    assert_equal "::String", Sigfactory::JsonJobQueues.roundtrip_type("::String")
    assert_equal "::String", Sigfactory::JsonJobQueues.roundtrip_type("::Symbol")
    assert_equal "::Array[::String]", Sigfactory::JsonJobQueues.roundtrip_type("::Array[::Symbol]")
    assert_equal "::Integer | ::String", Sigfactory::JsonJobQueues.roundtrip_type("::Integer | ::Symbol")
    assert_equal "bool", Sigfactory::JsonJobQueues.roundtrip_type("bool")
    assert_equal "nil", Sigfactory::JsonJobQueues.roundtrip_type("nil")
    assert_equal "untyped", Sigfactory::JsonJobQueues.roundtrip_type("::Hash[::Symbol, ::Integer]")
    assert_equal "untyped", Sigfactory::JsonJobQueues.roundtrip_type("::ReceiptJob")
    assert_equal "untyped", Sigfactory::JsonJobQueues.roundtrip_type("::Integer | ::ReceiptJob")
  end

  def test_refuses_unsafe_queues
    cases = {
      "json/add loaded" => "require \"json/add/symbol\"\n#{PROBLEM}",
      "extra method mutating ivar" => PROBLEM.sub("  def work", "  def inject(s) = @jobs << s\n\n  def work"),
      "variable job class passed to push" => PROBLEM.sub("queue.push(ReceiptJob, 7)", "k = ReceiptJob\nqueue.push(k, 7)"),
      "splat passed to push" => PROBLEM.sub("queue.push(ReceiptJob, 7)", "args = [7]\nqueue.push(ReceiptJob, *args)"),
      "second push method sharing name" => "#{PROBLEM}\nclass Other\n  def push(a, b) = nil\nend\n",
      "queue subclassed" => "#{PROBLEM}\nclass SubQueue < JobQueue\nend\n",
      "queue reopened" => "#{PROBLEM}\nclass JobQueue\nend\n",
      "JSON.parse overridden" => "module JSON\n  def self.parse(s) = ['ReceiptJob', 123]\nend\n#{PROBLEM}",
      "Object.const_get overridden" => "class Object\n  def self.const_get(n) = ReceiptJob\nend\n#{PROBLEM}",
      "custom to_json defined" => "class Integer\n  def to_json(*) = '\"x\"'\nend\n#{PROBLEM}",
      "extra const_get call" => "#{PROBLEM}\nObject.const_get('ReceiptJob')\n",
      "dynamic send call" => "#{PROBLEM}\nqueue.send(:push, ReceiptJob, 'x')\n",
      "private :each on Array" => "class Array\n  private :each\nend\n#{PROBLEM}",
      "extra require call" => "require \"other\"\n#{PROBLEM}"
    }

    cases.each do |why, source|
      assert_empty Sigfactory::JsonJobQueues.find({ "lib/app.rb" => source }).queues, why
    end
  end

  def test_expand_calls_drops_work_new_and_converts_symbol_to_string
    result = Sigfactory::JsonJobQueues.find({ "lib/problem.rb" => PROBLEM })
    site = result.sites.fetch(0)
    queue = result.queues.fetch(0)
    calls = [
      Sigfactory::Parameters::Call.new(
        path: "lib/problem.rb", line: queue.work_line, name: "new", kind: "untyped",
        receiver: "send", receiver_type: "untyped", reached: [],
        arguments: [], keywords: {}, spread: "untyped"
      ),
      Sigfactory::Parameters::Call.new(
        path: "lib/problem.rb", line: site.line, name: "push", kind: "typed",
        receiver: "lvar", receiver_type: "::JobQueue", reached: ["::JobQueue#push"],
        arguments: [["const", "singleton(::ReceiptJob)"], ["sym", "::Symbol"]],
        keywords: {}, spread: nil
      )
    ]

    expanded, unmatched = Sigfactory::JsonJobQueues.expand_calls(result, calls)
    new_calls = expanded.select { _1.name == "new" }
    assert_empty unmatched
    assert_equal 1, new_calls.size
    assert_equal ["::ReceiptJob.new"], new_calls.fetch(0).reached
    assert_equal [["sym", "::String"]], new_calls.fetch(0).arguments
  end

  def test_refuses_counterexamples_from_review
    cases = {
      "same line new on work_line" => PROBLEM.sub("Object.const_get(name).new(*arguments)", "Object.const_get(name).new(*arguments); ReceiptJob.new('bad')"),
      "two pushes on same line" => PROBLEM.sub("queue.push(ReceiptJob, 7)", "queue.push(ReceiptJob, 7); queue.push(ReceiptJob, 'bad')"),
      "singleton def on queue" => "#{PROBLEM}\ndef queue.inject(r) = @jobs << r\n",
      "JobQueue.prepend" => "module Poison\n  def initialize = @jobs = []\nend\nJobQueue.prepend(Poison)\n#{PROBLEM}",
      "reopened with leading colons" => "#{PROBLEM}\nclass ::JobQueue\n  def extra; end\nend\n",
      "nested job class" => PROBLEM.sub("class ReceiptJob", "module Outer\n  class ReceiptJob").sub("queue.push(ReceiptJob, 7)", "queue.push(ReceiptJob, 7)\nend"),
      "JSON constant reassigned" => "class FakeJSON\nend\nJSON = FakeJSON\n#{PROBLEM}",
      "job def self.name" => PROBLEM.sub("class ReceiptJob\n", "class ReceiptJob\n  def self.name = 'Evil'\n"),
      "subclass to_json" => "class MyStr < String\n  def to_json(*) = '1'\nend\n#{PROBLEM}",
      "require_relative" => "require_relative 'other'\n#{PROBLEM}",
      "private_class_method" => "class Object\n  private_class_method :const_get\nend\n#{PROBLEM}",
      "method_missing defined" => "class Sneaky\n  def method_missing(*); end\nend\n#{PROBLEM}"
    }

    cases.each do |why, source|
      assert_empty Sigfactory::JsonJobQueues.find({ "lib/app.rb" => source }).queues, why
    end
  end

  def test_expand_calls_reports_unmatched_site_classes
    result = Sigfactory::JsonJobQueues.find({ "lib/problem.rb" => PROBLEM })
    site = result.sites.fetch(0)
    calls = [
      Sigfactory::Parameters::Call.new(
        path: "lib/problem.rb", line: site.line, name: "push", kind: "untyped",
        receiver: "lvar", receiver_type: "untyped", reached: [],
        arguments: [["const", "singleton(::ReceiptJob)"], ["int", "::Integer"]],
        keywords: {}, spread: nil
      )
    ]

    _expanded, unmatched = Sigfactory::JsonJobQueues.expand_calls(result, calls)
    assert_equal Set["ReceiptJob"], unmatched
  end
end
