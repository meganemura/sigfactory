# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "class_tests"
require_relative "duration_sums"
require_relative "ends/memo_ends"
require_relative "next_values"
require_relative "doubts/reassigned"
require_relative "repeated_reads"
require_relative "doubts/rest_keys"

module Sigfactory
  # What a template passes to the app's methods, as far as it can be
  # trusted. It is pure: the Ruby of each template, and the calls and the
  # writes of locals that the checker found in them, in, the calls out, each
  # argument untyped where the checker may be wrong about it.
  #
  # The same rules hold an argument in a template and in the app's Ruby
  # files (Reassigned, NextValues, RepeatedReads, FrameWrites, ReplacedCalls,
  # OverriddenCalls, ClassTests, DurationSums). Two more hold here alone, since no rule follows them
  # through a page: a collection, which the page may change after a line
  # that the checker typed it at, and a type that names a class of
  # sigfactory's own, such as the class of the view.
  #
  # It knows Prism through the rules it asks, and nothing of Steep, Rails, or
  # files.
  class PageHolds
    # A mark of the rounds alone (Workspace.current_hidden) names no such
    # class: what a page passes with one is a value of the class beside it.
    UNFOLLOWED = /::(?:Array|Hash|Set)\b|::Sigfactory\b(?!::_CurrentHeld_)|\bself\b|\[/ #: Regexp

    # @rbs @texts: Hash[String, String]
    # @rbs @pure: Set[String]
    # @rbs @replaced: ReplacedCalls
    # @rbs @overridden: OverriddenCalls
    # @rbs @tests: ClassTests
    # @rbs @library: ^(String) -> bool
    # @rbs @held: Set[[String, Integer]]

    # texts holds the Ruby of each template by the path that the checker reads
    # it by, and written the lines there that read a local which code
    # elsewhere may write (FrameWrites).
    # @rbs texts: Hash[String, String]
    # @rbs written: Hash[String, Set[Integer]]
    # @rbs pure: Set[String]
    # @rbs replaced: ReplacedCalls
    # @rbs overridden: OverriddenCalls
    # @rbs tests: ClassTests
    # @rbs library: ^(String) -> bool
    #: (Hash[String, String], Hash[String, Set[Integer]], pure: Set[String], replaced: ReplacedCalls, overridden: OverriddenCalls, tests: ClassTests, library: ^(String) -> bool) -> void
    def initialize(texts, written, pure:, replaced:, overridden:, tests:, library:)
      @texts = texts
      @pure = pure
      @replaced = replaced
      @overridden = overridden
      @tests = tests
      @library = library
      @held = Set.new
      texts.each do |path, text|
        lines = [NextValues.scan(text), MemoEnds.used(text), RestKeys.scan(text)].map(&:lines) + Reassigned.scan(text).checks.map(&:lines) + [written.fetch(path)]
        lines.each { |found| found.each { @held << [path, _1] } }
      end
    end

    # The calls with the path of the template itself.
    # @rbs calls: Array[Parameters::Call]
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs lengths: Set[String] -- the readers that may give a Duration (DurationSums.given)
    # @rbs forwarded: Set[String]? -- those that a method of the app's may hand on (DurationSums.forwarded), nil for any
    #: (Array[Parameters::Call], Array[Reassigned::LocalWrite], ?Set[String], ?forwarded: Set[String]?) -> Array[Parameters::Call]
    def calls(calls, writes, lengths = Set.new, forwarded: nil)
      held = @held | @replaced.affected(calls, below: @overridden.found([], calls)).last
      RepeatedReads.of(@texts, calls, @pure).each { |(path, _), found| found.lines.each { held << [path, _1] } }
      dated = DurationSums.dated(writes)
      calls.group_by(&:path).each do |path, found|
        text = @texts.fetch(path)
        [@tests.scan(text, found), DurationSums.scan(text, found, dated.fetch(path, Set.new), timed: @tests.timed?, library: @library, given: lengths, forwarded: forwarded)].each { |one| one.lines.each { held << [path, _1] } }
      end
      writes.select(&:loose).group_by(&:path).each do |path, rows|
        Reassigned.loose(@texts.fetch(path), rows.to_set { [_1.line, _1.column] }).lines.each { held << [path, _1] }
      end
      calls.map do |call|
        all = held.include?([call.path, call.line])
        call.with(path: call.path.delete_suffix(".rb"), arguments: call.arguments.map { |node, type| [node, all ? "untyped" : followed(type)] },
                  keywords: call.keywords.transform_values { all ? "untyped" : followed(_1) })
      end
    end

    private

    # @rbs type: String
    #: (String) -> String
    def followed(type) = type.match?(UNFOLLOWED) ? "untyped" : type
  end
end
