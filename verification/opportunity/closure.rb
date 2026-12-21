# frozen_string_literal: true

# The question every ranking asks of a graph: which slots would be typed if
# these gaps were closed? It reads the rows graph.rb writes and nothing
# else, so it needs neither sigfactory nor a checker.
require "json"
require "set"

module OpportunityGraph
  # The rows of a graph file. A view class repeats the variables of its
  # controller and a test helper ships nothing, so a ranking leaves both out.
  def self.rows(path) = JSON.parse(File.read(path)).fetch("slots").reject { _1["slot"].include?("::Sigfactory::Views") || _1["slot"].include?("TestHelper") }

  # What a set of closed gaps would type. A slot is typed once every need
  # of it is, so the answer is the least fixpoint, and slots that wait only
  # for each other stay untyped.
  class Closure
    def initialize(rows)
      @needs = rows.reject { _1["type"] }.to_h { [_1["slot"], _1["needs"].to_set] }
      @waiting = Hash.new { |all, key| all[key] = [] }
      @needs.each { |slot, needs| needs.each { |need| @waiting[need] << slot } }
    end

    attr_reader :needs

    def typed(gaps, after: true)
      gaps = gaps.to_set
      left = {}
      queue = []
      @needs.each do |slot, needs|
        open = needs.reject { gaps.include?(_1) || (after && _1.start_with?("after:")) }
        left[slot] = open.to_set
        queue << slot if open.empty?
      end
      found = queue.to_set
      while (slot = queue.shift)
        @waiting.fetch(slot, []).each do |other|
          next if found.include?(other)

          left[other].delete(slot)
          next unless left[other].empty?

          found << other
          queue << other
        end
      end
      found
    end

    # Every gap a slot reaches, or nil where a cycle stands in the way.
    def gaps
      reach = {}
      @needs.each_key do |slot|
        seen = Set[slot]
        queue = [slot]
        found = Set.new
        while (each = queue.shift)
          @needs.fetch(each).each do |need|
            if @needs.key?(need)
              queue << need if seen.add?(need)
            else
              found << need
            end
          end
        end
        reach[slot] = found
      end
      reach
    end
  end
end
