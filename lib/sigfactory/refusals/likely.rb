# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../diagnosis"
require_relative "../facts"

module Sigfactory
  # Says which findings of a check are of a kind that people found no wrong
  # one of, when they read the findings of real Rails apps one by one. It is a
  # count of the past and no proof: a new app may have the first wrong one,
  # and the kind then leaves the list. So `check` prints the counts beside
  # the findings.
  #
  # A kind belongs here only where the checker or Rails itself gives it a
  # name of its own. A slice cut out of a mixed kind until no wrong one is
  # left has no wrong one by its making, and says nothing about the next app.
  #
  # It is pure: a diagnostic and the facts in, a kind out. It knows nothing
  # of the checker, files, or the shelf.
  module Likely
    # name is what JSON calls the kind. graded counts the findings that were
    # read, all of them right, and apps the apps they came from.
    Kind = Data.define(
      :name, #: String
      :words, #: String
      :graded, #: Integer
      :apps #: Integer
    )

    # Findings of the four apps the rules were made on, and of four that no
    # rule had seen, each place counted once, code outside the tests.
    ACTION = Kind.new(name: "missing_action", words: "a route to an action that its controller does not have", graded: 329, apps: 6) #: Kind
    # A deprecated constant is left out: `DateTime.current` is marked so in
    # Ruby's signatures, and Rails goes on using it.
    DEPRECATED = Kind.new(name: "deprecated_method", words: "a call of a deprecated method", graded: 4, apps: 3) #: Kind
    KINDS = [ACTION, DEPRECATED].freeze #: Array[Kind]

    # Below this, a kind says that its count is small.
    FEW = 30 #: Integer

    MISSING = /\AType `(::[\w:]+)` does not have method `([^`]+)`\z/ #: Regexp
    # The tests were not graded with the rest.
    TESTS = %r{\A(?:test|spec)/} #: Regexp

    # @rbs diagnostic: Diagnostic
    # @rbs facts: Facts
    #: (Diagnostic, Facts) -> Kind?
    def self.kind(diagnostic, facts)
      return if facts.read_from == "text" || diagnostic.path.match?(TESTS)
      return DEPRECATED if diagnostic.id == "Ruby::DeprecatedReference" && diagnostic.message.start_with?("The method is deprecated")

      controller, action = diagnostic.message.match(MISSING)&.captures
      ACTION if controller && facts.routes.any? { _1.answer == "none" && _1.path == diagnostic.path && _1.line == diagnostic.line && _1.controller == controller && _1.action == action }
    end

    # The lines of the printed findings: each kind under its words and its
    # count, then the others under a line that says why they stand apart.
    # @rbs printed: Array[Diagnostic]
    # @rbs kind: ^(Diagnostic) -> Kind?
    #: (Array[Diagnostic], ^(Diagnostic) -> Kind?) { (Diagnostic) -> String } -> Array[String]
    def self.lines(printed, kind, &line)
      groups = printed.group_by(&kind)
      written = [] #: Array[String]
      KINDS.each do |each|
        rows = groups.fetch(each, [])
        next if rows.empty?

        few = " (a small number)" if each.graded < FEW
        written << "Likely (#{rows.size}): #{each.words}. #{each.graded} graded in #{each.apps} real apps, none wrong#{few}."
        written.concat(rows.map(&line)) << ""
      end
      rest = printed.reject { kind.call(_1) }
      return written.take(written.size - 1) if rest.empty? && !written.empty?

      written << "Needs review (#{rest.size}): findings of these kinds can be wrong." unless rest.empty?
      written.concat(rest.map(&line))
    end
  end
end
