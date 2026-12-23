# frozen_string_literal: true

# A library's own `fail`, reached by a call on self in a class or a module
# of the app: Concurrent::Promise#fail and Rack::Files#fail give a value.
SHOP = { "write" => {
  "app/models/later.rb" => <<~SRC,
    class Later < Concurrent::Promise
      def get(flag = false) = flag ? "a" : fail("x")
    end
  SRC
  "app/models/gives_up.rb" => <<~SRC,
    module GivesUp
      def give_up(flag = false) = flag ? "a" : fail("x")
    end
  SRC
  "app/models/later_too.rb" => <<~SRC,
    class LaterToo < Concurrent::Promise
      include GivesUp
    end
  SRC
  "app/models/sent_files.rb" => <<~SRC,
    class SentFiles < Rack::Files
      def get(flag = false) = flag ? "a" : fail(404, "none")
    end
  SRC
  "app/models/watched.rb" => <<~SRC,
    module Watched
      def watch(flag = false) = flag ? "a" : raise("x")
    end
  SRC
  "app/models/shown_worker.rb" => <<~SRC,
    class ShownWorker < SimpleDelegator
      def get(flag = false) = flag ? "a" : raise("x")
      def self.made = new(Thread.new {}.tap(&:join))
    end
  SRC
  "app/models/tail.rb" => <<~SRC,
    module Tail
      extend ActiveSupport::Concern
      def tail(flag = false) = flag ? "a" : raise("x")
    end
  SRC
  "app/models/tail_worker.rb" => <<~SRC,
    class TailWorker < Thread
      include Tail
    end
  SRC
  "app/models/worker.rb" => <<~SRC
    class Worker < Thread
      include Watched
    end
  SRC
} }.freeze
CASES = [
  ["a child of Concurrent::Promise", nil, "[1]", "Later#get"],
  ["a module in a child of Concurrent::Promise", nil, "[1]", "GivesUp#give_up"],
  ["a child of Rack::Files", nil, "[404, {}, []]", "SentFiles#get"],
  ["a module in a child of Thread", nil, "nil", "Watched#watch"],
  ["a delegator of a Thread", nil, "nil", "ShownWorker#get"],
  ["a concern in a child of Thread", nil, "nil", "Tail#tail"]
].freeze
