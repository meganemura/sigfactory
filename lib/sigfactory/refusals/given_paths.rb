# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # The refusals of a Pathname that Ruby takes:
  #
  #     Rails.root.glob("spec/support/**/*.rb").each { |file| require file }
  #
  # Ruby asks the path of what it is given (`to_path`), and the signatures of
  # some of its methods name a String alone. Rails answers its paths as
  # Pathnames, so the line above is in the test helper of many applications.
  #
  # A refusal goes only where the call reaches one of the methods below and
  # the Pathname is the argument that was seen to work, on Ruby 3.4 and 4.0.
  # The rest stays: `system(path)` raises, while `system("ls", chdir: path)`
  # does not. A method of the application under the same name is another
  # method, so its refusals stay as well.
  #
  # The checker names no method for a call it refused. So `written` gives the
  # text with `.to_s` behind each such argument, and the calls the checker
  # finds in that text say which method each one reaches.
  #
  # It is pure: a text, the diagnostics, and the calls the checker found in.
  # It knows Prism and nothing of Steep or files.
  class GivenPaths
    REFUSED = /\ACannot pass a value of type `::Pathname` as an argument of type `/ #: Regexp

    # The place of the argument that may be a Pathname, by method: how many
    # stand in front of it, or its keyword. A module function goes by either
    # sign.
    TAKEN = {
      "::Kernel#require" => 0, "::Kernel.require" => 0,
      "::Kernel#require_relative" => 0, "::Kernel.require_relative" => 0,
      "::Kernel#load" => 0, "::Kernel.load" => 0,
      "::Kernel#system" => :chdir, "::Kernel.system" => :chdir,
      "::Kernel#spawn" => :chdir, "::Kernel.spawn" => :chdir,
      "::JSON#load_file" => 0, "::JSON.load_file" => 0, "::JSON#load_file!" => 0, "::JSON.load_file!" => 0,
      "::Logger#initialize" => 0, "::Logger.new" => 0,
      "::Digest::Instance#file" => 0, "::Digest::Class.file" => 0,
      "::Tempfile.create" => 1, "::Tempfile.new" => 1
    }.freeze #: Hash[String, Integer | Symbol]

    # A refused argument: the diagnostic, the call it is handed to, its place
    # there, and the node itself.
    Given = Data.define(
      :row, #: Diagnostic
      :call, #: Prism::CallNode
      :place, #: Integer | Symbol
      :node #: Prism::Node
    )

    # @rbs @text: String
    # @rbs @given: Array[Given]

    # Whether the checker refused a Pathname as an argument.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = diagnostic.id == "Ruby::ArgumentTypeMismatch" && diagnostic.message.match?(REFUSED)

    # The text of a file, and what the checker refused in it.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    #: (String, Array[Diagnostic]) -> void
    def initialize(text, refused)
      @text = text
      @given = given(Trees.parse(text).value, refused.select { GivenPaths.may?(_1) })
    end

    # The text the checker is to read, or nil where no such argument stands
    # at a place that may take a path.
    #: () -> String?
    def written
      return if @given.empty?

      bytes = @text.b
      @given.map { _1.node.location }.sort_by { -_1.start_offset }.each do |location|
        bytes[location.start_offset...location.end_offset] = "(#{bytes[location.start_offset...location.end_offset]}).to_s"
      end
      bytes.force_encoding(@text.encoding)
    end

    # The refusals of a path that Ruby takes, by the calls of the written
    # text.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Diagnostic]
    def gone(calls)
      # A call has no column, so all of a line with the name must agree.
      reached = calls.group_by { [_1.line, _1.name] }.transform_values { |rows| rows.flat_map(&:reached).uniq }
      @given.filter_map do |one|
        lines = [one.call.location.start_line, (one.call.message_loc || one.call.location).start_line].uniq
        names = lines.flat_map { reached.fetch([_1, one.call.name.to_s], []) }
        one.row if !names.empty? && names.all? { TAKEN[_1] == one.place }
      end
    end

    private

    # Each refused argument that stands where some method may take a path.
    # @rbs tree: Prism::Node
    # @rbs refused: Array[Diagnostic]
    #: (Prism::Node, Array[Diagnostic]) -> Array[Given]
    def given(tree, refused)
      rows = refused.to_h { [[_1.line, _1.column], _1] }
      found = [] #: Array[Given]
      pending = rows.empty? ? [] : [tree] #: Array[Prism::Node]
      while (node = pending.pop)
        pending.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode)

        placed(node).each do |place, value|
          row = rows[[value.location.start_line, value.location.start_character_column]]
          found << Given.new(row: row, call: node, place: place, node: value) if row && TAKEN.value?(place)
        end
      end
      found
    end

    # The arguments of a call by their place. What stands behind a splat has
    # none that the text settles, and `chdir:` alone has no text to write to.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Hash[Integer | Symbol, Prism::Node]
    def placed(call)
      found = {} #: Hash[Integer | Symbol, Prism::Node]
      (call.arguments&.arguments || []).each_with_index do |node, at|
        case node
        when Prism::SplatNode then break
        when Prism::KeywordHashNode
          node.elements.each do |pair|
            next unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

            found[key.unescaped.to_sym] = pair.value unless pair.value.is_a?(Prism::ImplicitNode)
          end
        else found[at] = node
        end
      end
      found
    end
  end
end
