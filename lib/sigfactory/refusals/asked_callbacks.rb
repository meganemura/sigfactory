# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../filtered_lists"
require_relative "../trees"

module Sigfactory
  # What the condition of a model's callback says of the method it runs:
  #
  #     before_save :squish_note, if: :note?
  #
  #     def squish_note = self.note = note.squish
  #
  # Rails asks the condition right ahead of the method, on the same record, so
  # the note is no nil where the method starts. `edits` writes
  # `[note].compact.fetch(0)` in place of each read there, up to the first call
  # that may give the note another value, and the checker says what is left of
  # its refusals. A question such as `note||raise` would hold for the checker
  # behind that call too.
  #
  # A method counts where every place that names it, in any text of the app but
  # for comments, is a def or such a callback, so nothing else runs it, and where
  # no def of it calls super, since a def below it could take the value away
  # first. A name that a text puts together from parts is not seen. No type stands on this.
  #
  # The insert of a row has written its times (`created_at`), so a method that
  # only callbacks behind an insert run reads them so too, unless a text may
  # turn the times of the class off.
  #
  # It is pure: the texts of the app and the names of the readers in, and for a
  # tree the places and what to write there out. It knows Prism and nothing of
  # Steep or files.
  class AskedCallbacks
    MACROS = %i[
      validate before_validation after_validation before_save after_save before_create after_create before_update after_update before_destroy after_destroy
      after_commit after_save_commit after_create_commit after_update_commit after_destroy_commit after_rollback after_touch
    ].freeze #: Array[Symbol]
    # What runs behind the insert of a row alone, and what the insert fills.
    INSERTED = %i[after_create after_create_commit].freeze #: Array[Symbol]
    TIMES = %w[created_at created_on updated_at updated_on].freeze #: Array[String]
    # The writes of many rows that take `record_timestamps:` for that call
    # alone, and run no callback.
    BULK = %i[insert insert! insert_all insert_all! upsert upsert_all].freeze #: Array[Symbol]
    # The superclasses that say of a class that it has no callback of another.
    TOP = %w[ApplicationRecord ActiveRecord::Base].freeze #: Array[String]
    # The class that another one stands below, as the text writes it.
    ABOVE = /(?:\bclass\s+[\w:]+\s*<\s*|\bClass\.new[\s(]+)([\w:]+)/ #: Regexp
    BELOW = /\bclass\s+([\w:]+)\s*<\s*(?:::)?(?:#{Regexp.union(TOP).source})(?![\w:])/ #: Regexp
    # The calls on self, beside the readers, that change no column.
    STILL = %i[errors id class logger new_record? persisted? changed? raise puts format].freeze #: Array[Symbol]

    # What gives a text or a time that is not blank for one that is not, so the
    # column keeps a value where it is written back.
    KEEPING = %i[
      strip squish lstrip rstrip downcase upcase capitalize titleize titlecase swapcase to_s truncate unicode_normalize
      beginning_of_minute beginning_of_hour beginning_of_day end_of_day
    ].freeze #: Array[Symbol]
    CALLED = /\b(?:#{MACROS.join("|")})\b.*\bif:|\b(?:#{INSERTED.join("|")})\b/ #: Regexp

    # @rbs @asked: Hash[Symbol, Array[[String?, Array[String]]]]
    # @rbs @untimed: Set[String]?
    # @rbs @readers: Set[String]
    # @rbs @columns: Set[String]
    # @rbs @defines: ^(String) -> bool
    # @rbs @normalized: bool
    # @rbs @above: Set[String]

    # readers are the columns and associations of the models, and columns those
    # of them that answer `note?` too. defines says whether a text of the app
    # defines a method of a name, which may answer in Rails' place.
    # @rbs texts: Array[String]
    # @rbs readers: Set[String]
    # @rbs columns: Set[String]
    # @rbs &defines: (String) -> bool
    #: (Array[String], Set[String], Set[String]) { (String) -> bool } -> void
    def initialize(texts, readers, columns, &defines)
      @readers = readers
      @columns = columns
      @defines = defines
      # A normalizer may make a nil of what is written.
      @normalized = texts.any?(/\bnormalizes\b/)
      @untimed = untimed(texts)
      @above = texts.flat_map { |text| text.scan(ABOVE).map { |name,| name.to_s.split("::").last.to_s } }.to_set << "ApplicationRecord"
      some = {} #: Hash[Symbol, Array[[String?, Array[String]]]]
      texts.each { |text| callbacks(Trees.parse(text).value, nil, some) if CALLED.match?(text) }
      names = some.select { |_, rows| rows.any? { |_, asked| asked.any? } }.keys
      word = names.empty? ? nil : /(?<!\w)(?:#{Regexp.union(names.map(&:to_s)).source})(?![\w?!=])/
      texts = word ? texts.select { _1.match?(word) } : [] #: Array[String]
      # Each callback that names one of them, those with no condition too.
      given = {} #: Hash[Symbol, Array[[String?, Array[String]]]]
      texts.each { |text| callbacks(Trees.parse(text).value, nil, given) }
      given = given.slice(*names)
      seen = names.to_h { [_1, 0] } #: Hash[Symbol, Integer]
      told = given.transform_values(&:size)
      texts.each do |text|
        next unless word

        parsed = Trees.parse(text)
        text.scan(word) { |name| seen[name.to_s.to_sym] = seen.fetch(name.to_s.to_sym) + 1 }
        parsed.comments.each { |comment| comment.slice.scan(word) { |name| seen[name.to_s.to_sym] = seen.fetch(name.to_s.to_sym) - 1 } }
        defs(parsed.value) { |one, _| told[one.name] = told.fetch(one.name) + (alone?(one) ? 1 : 0) if told.key?(one.name) }
      end
      @asked = given.select { |name, _| seen[name] == told[name] }
    end

    # Each place is as FilteredLists gives it.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def edits(program)
      return [] if @asked.empty?

      found = [] #: Array[FilteredLists::place]
      defs(program) do |one, owner|
        names = asked_of(one.name, owner)
        next unless one.receiver.nil? && one.parameters.nil?

        names.each do |name|
          first = change(one.body, name)
          upto = first || one.location.end_offset
          reads(one.body, name) { |read, kept| found << FilteredLists.over(read.location, "[#{read.slice}].compact.fetch(0)") if read.location.start_offset < upto && (first.nil? || !kept) }
        end
      end
      found
    end

    private

    # The classes that a text turns the times off for, by the constant's last
    # name, or nil where it may be any.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[String]?
    def untimed(texts)
      found = Set.new #: Set[String]
      # A class below another model may run that one's methods.
      apart = texts.flat_map { |text| text.scan(BELOW).map { |name,| name.to_s.split("::").last.to_s } }
      texts.each do |text|
        bulk = text.include?("record_timestamps:") ? bulk_options(Trees.parse(text).value) : [] #: Array[Integer]
        text.scan(/([\w:]*)(?:\.|&\.)?\s*\brecord_timestamps\b/) do |before,|
          next if bulk.include?((Regexp.last_match || raise).byteoffset(0).last)

          name = before.to_s.split("::").last.to_s
          return nil unless before.to_s.match?(/\A(?:::)?[A-Z][\w:]*\z/) && apart.include?(name) && name != "ApplicationRecord"

          found << name
        end
      end
      found
    end

    # Where the word `record_timestamps` ends as an option of a write of many
    # rows, unless the app has a method of that write's name.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[Integer]
    def bulk_options(program)
      found = [] #: Array[Integer]
      within(program) do |node, _|
        next unless node.is_a?(Prism::CallNode) && BULK.include?(node.name) && !@defines.call(node.name.to_s)

        options = node.arguments&.arguments&.last
        next unless options.is_a?(Prism::KeywordHashNode)

        options.elements.each do |pair|
          key = pair.key if pair.is_a?(Prism::AssocNode)
          found << key.location.start_offset + "record_timestamps".bytesize if key.is_a?(Prism::SymbolNode) && key.unescaped == "record_timestamps"
        end
      end
      found
    end

    # What every callback asks that may run the method of the class. A class
    # right below the top one runs its own callbacks alone.
    # @rbs name: Symbol
    # @rbs owner: String?
    #: (Symbol, String?) -> Array[String]
    def asked_of(name, owner)
      rows = @asked.fetch(name, []).select { |at, _| owner.nil? || at.nil? || at == owner }.map(&:last)
      rows.reduce(rows.first || []) { _1 & _2 }
    end

    # Each read, and whether it stands in a block, which code may keep and run
    # behind a change that the text has further on.
    # @rbs node: Prism::Node?
    # @rbs name: String
    # @rbs kept: bool
    # @rbs &block: (Prism::CallNode, bool) -> void
    #: (Prism::Node?, String, ?bool) { (Prism::CallNode, bool) -> void } -> void
    def reads(node, name, kept = false, &block)
      # `{ note: }` has no place for more than the name, and a lambda may run
      # at any time.
      return if node.nil? || node.is_a?(Prism::ImplicitNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::DefNode)

      yield node, kept if node.is_a?(Prism::CallNode) && node.name.to_s == name && !node.safe_navigation? && node.arguments.nil? && node.block.nil? && on_record?(node.receiver, nil)
      node.compact_child_nodes.each { reads(_1, name, kept || node.is_a?(Prism::BlockNode), &block) }
    end

    # Where the reader may first give another value: behind a call that may
    # change it, or at the head of the block or loop that holds one, or of the
    # `if` whose condition does, since a condition may stand behind the text it
    # guards. A call that may change it may do so ahead of its own block.
    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> Integer?
    def change(node, name)
      return if node.nil? || node.is_a?(Prism::DefNode)

      from = node.receiver if node.is_a?(Prism::CallNode)
      parts = node.compact_child_nodes
      parts -= [from] if from.is_a?(Prism::SelfNode)
      inner = parts.filter_map { change(_1, name) }.min
      case node
      when Prism::BlockNode, Prism::LambdaNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::BeginNode then inner && node.location.start_offset
      when Prism::IfNode, Prism::UnlessNode then change(node.predicate, name) ? node.location.start_offset : inner
      else inner || (((block = node.block if node.is_a?(Prism::CallNode)) || node).then { block ? _1.location.start_offset : _1.location.end_offset } if changes?(node, name))
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def changes?(node, name)
      case node
      when Prism::SelfNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::CallTargetNode, Prism::IndexTargetNode, Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode,
           Prism::IndexOperatorWriteNode, Prism::IndexAndWriteNode, Prism::IndexOrWriteNode then true
      when Prism::CallNode
        return false unless on_record?(node.receiver, nil)
        return node.block.is_a?(Prism::BlockArgumentNode) if node.arguments.nil? && @readers.include?(node.name.to_s) && !@defines.call(node.name.to_s)
        return !STILL.include?(node.name) || @defines.call(node.name.to_s) unless node.attribute_write?

        written = node.name.to_s.delete_suffix("=")
        return true if !@readers.include?(written) || @defines.call(node.name.to_s)
        return !kept?(node.arguments&.arguments&.first, name) if written == name

        # The key of an association changes what the association gives, and the
        # other way round.
        written.start_with?("#{name}_") || name.start_with?("#{written}_") || !(@columns.include?(name) && @columns.include?(written))
      else false
      end
    end

    # @rbs value: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> bool
    def kept?(value, name)
      return false unless value.is_a?(Prism::CallNode) && !value.safe_navigation?
      return value.name.to_s == name if on_record?(value.receiver, nil)

      !@normalized && KEEPING.include?(value.name) && !@defines.call(value.name.to_s) && kept?(value.receiver, name)
    end

    # What each callback asks, by the method that it runs, with the class it is
    # on where that takes no callback of another. One with no condition, or with
    # another, asks for nothing.
    # @rbs program: Prism::Node
    # @rbs owner: String?
    # @rbs given: Hash[Symbol, Array[[String?, Array[String]]]]
    #: (Prism::Node, String?, Hash[Symbol, Array[[String?, Array[String]]]]) -> void
    def callbacks(program, owner, given)
      within(program, owner) do |node, at|
        next unless node.is_a?(Prism::CallNode) && node.receiver.nil? && MACROS.include?(node.name)

        names = node.arguments&.arguments || []
        options = names.last
        asked = options.is_a?(Prism::KeywordHashNode) ? asked(options) : [] #: Array[String]
        asked |= times(at) if INSERTED.include?(node.name)
        names.each do |name|
          next unless name.is_a?(Prism::SymbolNode)

          method = name.unescaped.to_sym
          given.fetch(method) { given[method] = [] } << [at, asked]
        end
      end
    end

    # The times that the insert of a row of the class writes.
    # @rbs owner: String?
    #: (String?) -> Array[String]
    def times(owner)
      off = @untimed
      return [] if owner.nil? || off.nil? || off.include?(owner.split("::").last)

      TIMES.select { @readers.include?(_1) && !@defines.call(_1) }
    end

    # Each node, with the class around it.
    # @rbs program: Prism::Node
    # @rbs owner: String?
    # @rbs &block: (Prism::Node, String?) -> void
    #: (Prism::Node, ?String?) { (Prism::Node, String?) -> void } -> void
    def within(program, owner = nil, &block)
      waiting = [[program, owner, ""]] #: Array[[Prism::Node, String?, String]]
      while (row = waiting.shift)
        node, at, around = row
        block.call(node, at)
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          name = node.constant_path.slice
          around = name.start_with?("::") ? "#{name.delete_prefix("::")}::" : "#{around}#{name}::"
          at = around.delete_suffix("::")
          # A class below runs what stands on this one, as every model does
          # with ApplicationRecord, in the module of an engine too.
          at = nil unless node.is_a?(Prism::ClassNode) && TOP.include?(node.superclass&.slice&.delete_prefix("::")) && !@above.include?(at.split("::").last)
        end
        at = nil if node.is_a?(Prism::SingletonClassNode)
        waiting.concat(node.compact_child_nodes.map { [_1, at, around] })
      end
    end

    # @rbs options: Prism::KeywordHashNode
    #: (Prism::KeywordHashNode) -> Array[String]
    def asked(options)
      pairs = options.elements.map { |pair| [pair.key, pair.value] if pair.is_a?(Prism::AssocNode) }
      conditions = pairs.reject { |pair| pair && (key = pair.first).is_a?(Prism::SymbolNode) && %w[on prepend].include?(key.unescaped) }
      key, value = conditions.first
      return [] unless conditions.size == 1 && key.is_a?(Prism::SymbolNode) && key.unescaped == "if"

      case value
      when Prism::SymbolNode then [reader(value.unescaped, true)].compact
      when Prism::LambdaNode
        body = value.body
        only = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
        only ? held(only, parameter(value)) : []
      else []
      end
    end

    # The name that a lambda gives the record.
    # @rbs block: Prism::LambdaNode
    #: (Prism::LambdaNode) -> Symbol?
    def parameter(block)
      given = block.parameters
      only = given.parameters&.requireds&.first if given.is_a?(Prism::BlockParametersNode)
      only.name if only.is_a?(Prism::RequiredParameterNode)
    end

    # The readers that hold a value where the node does. A part of it that is no
    # plain question may do anything, so nothing holds behind it.
    # @rbs node: Prism::Node
    # @rbs record: Symbol?
    #: (Prism::Node, Symbol?) -> Array[String]
    def held(node, record)
      if node.is_a?(Prism::AndNode)
        left = held(node.left, record)
        return harmless?(node.right, record) ? left | held(node.right, record) : held(node.right, record)
      end
      return [] unless harmless?(node, record) && node.is_a?(Prism::CallNode)

      from = node.receiver
      return [reader(node.name.to_s, true)].compact if on_record?(from, record)

      # `note.present?` holds a note.
      from.is_a?(Prism::CallNode) && node.name == :present? && !@defines.call("present?") ? [reader(from.name.to_s, false)].compact : []
    end

    # Whether the node only asks: a reader of the record, or a question that no
    # text of the app answers.
    # @rbs node: Prism::Node
    # @rbs record: Symbol?
    #: (Prism::Node, Symbol?) -> bool
    def harmless?(node, record)
      return harmless?(node.left, record) && harmless?(node.right, record) if node.is_a?(Prism::AndNode)
      return false unless node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil? && !@defines.call(node.name.to_s)
      return harmless?(node.receiver, record) if node.name == :! && node.receiver

      from = node.receiver
      return node.name.end_with?("?") || @readers.include?(node.name.to_s) if on_record?(from, record)

      node.name.end_with?("?") && from.is_a?(Prism::CallNode) && on_record?(from.receiver, record) && harmless?(from, record)
    end

    # @rbs node: Prism::Node?
    # @rbs record: Symbol?
    #: (Prism::Node?, Symbol?) -> bool
    def on_record?(node, record) = node.nil? || node.is_a?(Prism::SelfNode) || (node.is_a?(Prism::LocalVariableReadNode) && node.name == record)

    # The reader that holds a value where the method of the name says yes.
    # @rbs name: String
    # @rbs question: bool
    #: (String, bool) -> String?
    def reader(name, question)
      read = question ? name.delete_suffix("?") : name
      read if (read == name ? @readers : @columns).include?(read) && !@defines.call(name) && !@defines.call(read)
    end

    # @rbs program: Prism::Node
    # @rbs &block: (Prism::DefNode, String?) -> void
    #: (Prism::Node) { (Prism::DefNode, String?) -> void } -> void
    def defs(program)
      within(program) { |node, at| yield node, at if node.is_a?(Prism::DefNode) }
    end

    # Whether the def hands nothing on to one above it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def alone?(node) = !node.is_a?(Prism::SuperNode) && !node.is_a?(Prism::ForwardingSuperNode) && node.compact_child_nodes.all? { alone?(_1) }
  end
end
