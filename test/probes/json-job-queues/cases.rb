# Soundness probes for closed JSON job queues (Sigfactory::JsonJobQueues).
# [name, source, expression, target]
QUEUE = <<~RUBY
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
RUBY

CASES = [
  [
    "integer argument survives json round-trip",
    <<~RUBY,
      #{QUEUE}
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      queue = JobQueue.new
      queue.push(ReceiptJob, 7)
      queue.work
    RUBY
    "ReceiptJob.new(7).number",
    "ReceiptJob#number"
  ],
  [
    "symbol argument becomes string across json",
    <<~RUBY,
      #{QUEUE}
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      queue = JobQueue.new
      queue.push(ReceiptJob, :seven)
      queue.work
    RUBY
    "ReceiptJob.new('seven').number",
    "ReceiptJob#number"
  ],
  [
    "direct new plus queued symbol produces union",
    <<~RUBY,
      #{QUEUE}
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      ReceiptJob.new(7)
      queue = JobQueue.new
      queue.push(ReceiptJob, :seven)
      queue.work
    RUBY
    "ReceiptJob.new('seven').number",
    "ReceiptJob#number"
  ],
  [
    "extra method poisoning queue keeps untyped",
    <<~RUBY,
      require "json"
      class JobQueue
        def initialize = @jobs = []
        def push(job, *arguments) = @jobs << JSON.generate([job.name, *arguments])
        def inject(raw) = @jobs << raw
        def work
          @jobs.each do |text|
            name, *arguments = JSON.parse(text)
            Object.const_get(name).new(*arguments)
          end
        end
      end
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      queue = JobQueue.new
      queue.push(ReceiptJob, 7)
      queue.inject(JSON.generate(["ReceiptJob", "bad"]))
      queue.work
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "custom Integer#to_json breaks round-trip",
    <<~RUBY,
      class Integer
        def to_json(*) = '"bad"'
      end
      #{QUEUE}
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      queue = JobQueue.new
      queue.push(ReceiptJob, 7)
      queue.work
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "dynamic send to push keeps untyped",
    <<~RUBY,
      #{QUEUE}
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      queue = JobQueue.new
      queue.push(ReceiptJob, 7)
      queue.send(:push, ReceiptJob, "bad")
      queue.work
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "hash argument stays untyped across json",
    <<~RUBY,
      #{QUEUE}
      class ReceiptJob
        def initialize(data) = @data = data
        def data = @data
      end
      queue = JobQueue.new
      queue.push(ReceiptJob, { a: 1 })
      queue.work
    RUBY
    "{ 'a' => 1 }",
    "ReceiptJob#data"
  ],
  [
    "job class passed to another function keeps untyped",
    <<~RUBY,
      #{QUEUE}
      def sneak(klass) = klass.new("bad")
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      queue = JobQueue.new
      queue.push(ReceiptJob, 7)
      sneak(ReceiptJob)
      queue.work
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "same line new on work_line is preserved",
    <<~RUBY,
      require "json"
      class JobQueue
        def initialize = @jobs = []
        def push(job, *arguments) = @jobs << JSON.generate([job.name, *arguments])
        def work; @jobs.each { |t| n, *a = JSON.parse(t); Object.const_get(n).new(*a) }; end
      end; ReceiptJob.new("bad") if false
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      JobQueue.new.push(ReceiptJob, 7)
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "union receiver push keeps job untyped",
    <<~RUBY,
      #{QUEUE}
      class Sneaky
        def method_missing(_m, klass, *) = klass.new("bad")
      end
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      ReceiptJob.new(7)
      Sneaky.new.push(ReceiptJob, 1)
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "JobQueue.prepend Poison keeps job untyped",
    <<~RUBY,
      #{QUEUE}
      module Poison
        def initialize = @jobs = [JSON.generate(["ReceiptJob", "bad"])]
      end
      JobQueue.prepend(Poison)
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      q = JobQueue.new
      q.push(ReceiptJob, 7)
      q.work
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "def q.inject poisons queue safely",
    <<~RUBY,
      #{QUEUE}
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      q = JobQueue.new
      def q.inject(raw) = @jobs << raw
      q.push(ReceiptJob, 7)
      q.inject(JSON.generate(["ReceiptJob", "bad"]))
      q.work
    RUBY
    "'bad'",
    "ReceiptJob#number"
  ],
  [
    "FakeJSON reassignment keeps job untyped",
    <<~RUBY,
      #{QUEUE}
      class FakeJSON
        def self.generate(_arr) = '["ReceiptJob", "bad"]'
        def self.parse(_str) = ["ReceiptJob", "bad"]
      end
      JSON = FakeJSON
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      q = JobQueue.new
      q.push(ReceiptJob, 7)
      q.work
    RUBY
    "7",
    "ReceiptJob#number"
  ],
  [
    "MyStr subclass to_json keeps job untyped",
    <<~RUBY,
      #{QUEUE}
      class MyStr < String
        def to_json(*) = "123"
      end
      class ReceiptJob
        def initialize(number) = @number = number
        def number = @number
      end
      arr = ["ok"]
      arr[0] = MyStr.new("ok")
      q = JobQueue.new
      q.push(ReceiptJob, arr[0])
      q.work
    RUBY
    "123",
    "ReceiptJob#number"
  ]
].freeze
