# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"

module Sigfactory
  # Tells RSpec's matcher `include` from Module#include, which has the same
  # name and mixes a module in:
  #
  #     expect(page).to include(story.title)
  #     expect(names).to include("a").and include("b")
  #
  # Ruby runs `expect` first. An example answers it, and no class or module
  # does, so on one of those the line raises before `include` runs. The
  # calls of `include` in what an expectation in a spec is given are the
  # matcher's, but for those in a block, whose self another call may choose.
  #
  # The readers that ask what the app may replace all look for the word, and
  # one such call may mix any module into anything for them. So each is given
  # to them as WORD, which has as many letters. Where a text of the app may
  # define `expect`, or may give RSpec's words to every object, every call
  # stays as it is.
  #
  # The checker reads the files as they are and answers with `include`, and
  # the readers find a call by its line and its name, so #called gives the
  # calls the name that the texts have.
  #
  # It is pure: texts in, texts out, each place where it was. It knows Prism
  # and nothing of Steep or files.
  class IncludeMatchers
    WORD = "includ_" #: String

    HINT = /\binclude\b/ #: Regexp

    # The nodes whose code runs on another self, or later.
    APART = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    # Where a text may give the words of an expectation to every object, a
    # class too.
    ANYWHERE = /\b(?:include|extend|prepend|send|include_context)\b[^\n]*\bMatchers\b/n #: Regexp

    # The setting that names the words RSpec offers. It defines none.
    SETTING = /\bsyntax\s*=\s*(?::expect\b|\[[^\]\n]*\]|%i\[[^\]\n]*\])/n #: Regexp

    # A def of one of the words, or the word spelled for a call to define it.
    OWN = /\bdef\s+(?:[\w:]+\s*\.\s*)?(?:expect|is_expected)(?![\w?!=])|\balias\s+:?(?:expect|is_expected)\b|(?<![&:\w]):["']?(?:expect|is_expected)(?![\w?!=:])|["'](?:expect|is_expected)["']/n #: Regexp

    # @rbs @own: bool
    # @rbs @lines: Hash[String, Set[Integer]]

    # Takes every text of the app, since any may define a name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @own = texts.each_value.any? { |text| text.b.then { _1.match?(ANYWHERE) || _1.gsub(SETTING, "").match?(OWN) } }
      @lines = {}
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def plain(texts)
      return texts if @own

      changed = texts.filter_map do |path, text|
        next unless ClosedWorld.spec?(path) && text.valid_encoding? && text.match?(HINT)

        out = plain_text(path, text)
        [path, out] unless out.equal?(text)
      end
      changed.empty? ? texts : texts.merge(changed.to_h)
    end

    # The checker's calls with the names that the texts of #plain have.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Parameters::Call]
    def called(calls)
      return calls if @lines.empty?

      calls.map { |call| call.name == "include" && @lines[call.path]&.include?(call.line) ? call.with(name: WORD) : call }
    end

    # The calls of the matcher in a tree.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::CallNode]
    def self.of(tree)
      found = Set.new.compare_by_identity #: Set[Prism::CallNode]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && expects?(node.receiver)

        given = [node.arguments].compact #: Array[Prism::Node]
        given.each do |each|
          given.concat(each.compact_child_nodes.reject { |part| APART.any? { part.is_a?(_1) } })
          found << each if each.is_a?(Prism::CallNode) && [:include, WORD.to_sym].include?(each.name) && each.receiver.nil?
        end
      end
      found.to_a
    end

    # Whether a call on the node runs an expectation's first word before all
    # else.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.expects?(node)
      return false unless node.is_a?(Prism::CallNode)

      node.receiver.nil? ? ClosedWorld::EXPECTING.include?(node.name) : expects?(node.receiver)
    end

    private

    # A line that also holds an `include` that stays is left as it is, since
    # a call of the checker says its line and its name alone.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> String
    def plain_text(path, text)
      program = Prism.parse(text).value
      found = IncludeMatchers.of(program)
      return text if found.empty?

      theirs = found.to_set.compare_by_identity
      stay = Set.new #: Set[Integer]
      nodes = [program] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        stay.merge(lines(node)) if node.is_a?(Prism::CallNode) && node.name == :include && !theirs.include?(node)
      end
      # What stays on one line of a call keeps its other lines too.
      loop { found.reject! { |call| lines(call).any? { stay.include?(_1) } && stay.merge(lines(call)) } or break }
      return text if found.empty?

      (@lines[path] ||= Set.new).merge(found.flat_map { lines(_1) })

      # The offsets are bytes.
      bytes = text.b
      found.filter_map(&:message_loc).each { bytes[_1.start_offset...(_1.end_offset)] = WORD }
      bytes.force_encoding(text.encoding)
    end

    # The lines a checker may say a call is on.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Integer]
    def lines(call) = [call.location.start_line, (call.message_loc || call.location).start_line].uniq
  end
end
