# frozen_string_literal: true
# rbs_inline: enabled

require "digest"

module Sigfactory
  module Guarded
    # What the walk asks outside the files and facts it received. A later
    # check of the same code can have different answers for any of these.
    Questions = Data.define(
      :made, #: ^(String, Symbol) -> bool
      :pages, #: ^(String, String) -> Hash[String, Array[ViewVariables::Page]?]
      :above, #: ^(String, String) -> bool
      :raising, #: ^(String) -> bool
      :framed #: ^() -> FrameWrites::Place?
    )

    # Keep only the questions the walk actually asked. The answers belong to
    # one settlement, and only to the checks after inference, never a round.
    class Readings
      # @rbs!
      #   type check = ^(Questions) -> bool
      #   type places = Hash[[String, String], Set[Integer]]
      #   type views = Hash[String, Hash[String, String]]
      #   type entry = [Array[check], Array[Note], Array[Note], places, views]
      # @rbs @kept: Hash[String, entry]

      #: () -> void
      def initialize
        @kept = {} #: Hash[String, entry]
      end

      # Replay the observations with the current reader. On a miss, collect
      # a new set, including questions that the old answers made unnecessary.
      #: (Array[untyped], Questions, Array[Note], places, views) { (Questions) -> Array[Note] } -> Array[Note]
      def read(inputs, current, roomless, single, loaded)
        key = fingerprint(inputs)
        return yield current unless key
        previous = @kept.delete(key)
        if previous && previous.first.all? { _1.call(current) }
          @kept[key] = previous
          roomless.replace(previous[2])
          single.replace(previous[3].transform_values(&:dup))
          loaded.replace(previous[4].transform_values(&:dup))
          return previous[1].dup
        end

        checks = [] #: Array[check]
        notes = yield Questions.new(
          made: ->(owner, name) { current.made.call(owner, name).tap { |v| checks << ->(q) { q.made.call(owner, name) == v } } },
          pages: ->(view, name) { current.pages.call(view, name).tap { |v| checks << ->(q) { q.pages.call(view, name) == v } } },
          above: ->(owner, name) { current.above.call(owner, name).tap { |v| checks << ->(q) { q.above.call(owner, name) == v } } },
          raising: ->(name) { current.raising.call(name).tap { |v| checks << ->(q) { q.raising.call(name) == v } } },
          framed: -> { current.framed.call.tap { |v| checks << ->(q) { q.framed.call == v } } }
        )
        @kept[key] = [checks, notes.dup, roomless.dup, single.transform_values(&:dup), loaded.transform_values(&:dup)]
        @kept.shift while @kept.size > 4
        notes
      end

      private

      #: (Array[untyped]) -> String?
      def fingerprint(inputs)
        Digest::SHA256.hexdigest(Marshal.dump(inputs))
      rescue TypeError
        # A reader can supply a hash with a default block. Walk it each time.
        nil
      end
    end
  end
end
