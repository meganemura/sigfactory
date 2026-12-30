# frozen_string_literal: true

# Lists where a small mistake can be planted in a Ruby text or an ERB
# template, and what to write there. README.md names the kinds and says why
# these. It is pure: it knows no app, no checker, and no file, and it never
# asks whether a place is one that sigfactory would see.

require "prism"

module Recall
  KINDS = %i[
    method_unknown method_borrowed helper_unknown constant_unknown key_unknown symbol_unknown ivar_unknown
    argument_missing argument_extra argument_class argument_nil arguments_swapped
    guard_removed lookup_loosened local_mixed result_lost
  ].freeze

  # from and size count bytes, since Prism's offsets do. note says which
  # form of the kind it is.
  Place = Data.define(:kind, :from, :size, :text, :note)

  # What the texts of an app spell: `words`, so that an invented name is no
  # name of it, and `calls`, the names called on an object by how many
  # arguments and whether a block they take.
  Names = Data.define(:words, :calls)

  LOOSER = { "find_by!" => "find_by", "first!" => "first", "last!" => "last", "sole" => "first" }.freeze
  ASKS = %i[present? nil? blank?].freeze

  module_function

  # The Ruby of a template with every other byte blank, so each place keeps
  # its offset. A tag ends a statement, as ERB makes it. `<%#` is a comment
  # and `<%%` a written `<%`.
  def ruby_of(template)
    out = template.b.gsub(/[^\n]/n, " ")
    template.b.scan(/<%(?![%#])[=-]*(.*?)[-]?%>/mn) do
      at = Regexp.last_match
      out[at.begin(1)...at.end(1)] = at[1]
      out[at.end(1)] = ";"
    end
    out.force_encoding(Encoding::UTF_8)
  end

  # A layout yields at its top level, which only the method that Action View
  # makes of it allows.
  def tree(text, erb:)
    read = erb ? Prism.parse(ruby_of(text), partial_script: true) : Prism.parse(text)
    read.success? ? read.value : nil
  end

  def names(texts)
    words = {} #: Hash[String, bool]
    calls = Hash.new { |all, key| all[key] = [] } #: Hash[[Integer, bool], Array[String]]
    texts.each do |text, erb|
      text.b.scan(/[A-Za-z_][A-Za-z0-9_]*/n) { |word| words[word.force_encoding(Encoding::UTF_8)] = true }
      each_node(tree(text, erb:)) do |node|
        next unless node.is_a?(Prism::CallNode) && node.receiver && name?(node)

        calls[shape(node)] |= [node.name.to_s]
      end
    end
    Names.new(words:, calls: calls.transform_values(&:sort))
  end

  def shape(node)
    [positional(node).size, !node.block.nil?]
  end

  def each_node(node, &block)
    return unless node

    yield node
    node.compact_child_nodes.each { |child| each_node(child, &block) }
  end

  # A call by a plain name: no operator, no index, no `a.b = c`, no `!a`.
  def name?(node)
    node.message_loc && node.name.match?(/\A[A-Za-z_]\w*[?!]?\z/) && node.message_loc.slice == node.name.to_s
  end

  def positional(node)
    (node.arguments&.arguments || []).grep_v(Prism::KeywordHashNode)
  end

  def splat?(node)
    (node.arguments&.arguments || []).any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
  end

  # Every place of a text. random only chooses what is written, such as
  # which other method; the caller chooses among the places.
  def places(text, erb:, names:, random:)
    root = tree(text, erb:) or return []

    found = [] #: Array[Place]
    each_node(root) { |node| calls_in(node, names, random, found) if node.is_a?(Prism::CallNode) }
    defined = [] #: Array[Integer]
    each_node(root) { |node| defined << node.constant_path.location.end_offset if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) }
    each_node(root) { |node| others_in(node, names, defined, found) }
    guards_in(root, found)
    locals_in(root, random, found)
    results_in(root, found) unless erb
    # A template's text between two tags is no Ruby, so a place never
    # reaches over one.
    found.reject! { |place| text.byteslice(place.from, place.size).include?("%>") } if erb
    found.uniq { [_1.kind, _1.from, _1.size] }.select { |place| tree(planted(text, place), erb:) }
  end

  def planted(text, place)
    bytes = text.b
    bytes[place.from, place.size] = place.text.b
    bytes.force_encoding(text.encoding)
  end

  # A name the app spells nowhere, one slip away from the written one.
  def unknown(name, names)
    mark = name[/[?!=]\z/].to_s
    word = name.delete_suffix(mark)
    slips = (1...word.size - 1).map { |i| word[0...i] + word[i + 1] + word[i] + word[i + 2..].to_s }
    slips = slips.reverse + ["#{word}s", "#{word}_x", "#{word}_xx"]
    slips.find { |slip| slip != word && !names.words[slip] } + mark
  end

  def calls_in(node, names, random, found)
    if name?(node)
      at = node.message_loc
      put(found, node.receiver ? :method_unknown : :helper_unknown, at, unknown(node.name.to_s, names))
      if node.receiver
        other = (names.calls.fetch(shape(node), []) - [node.name.to_s]).then { _1.sample(random: random) }
        put(found, :method_borrowed, at, other) if other
      end
    end
    arguments_in(node, random, found)
    looser(node, found)
    put(found, :guard_removed, node.call_operator_loc, ".", "safe call") if node.safe_navigation?
  end

  def arguments_in(node, random, found)
    return if splat?(node) || !name?(node)

    given = positional(node)
    all = node.arguments&.arguments || []
    if given.any?
      last = given.last
      put(found, :argument_missing, *without(node, all, last))
      found << Place.new(kind: :argument_extra, from: last.location.end_offset, size: 0, text: ", true", note: nil)
    elsif all.any?
      found << Place.new(kind: :argument_extra, from: all.first.location.start_offset, size: 0, text: "true, ", note: nil)
    else
      # `foo` alone may be the last word of a condition, so the argument
      # goes into parentheses of its own, which take the place of `()`.
      from = node.message_loc.end_offset
      found << Place.new(kind: :argument_extra, from:, size: node.closing_loc ? node.closing_loc.end_offset - from : 0, text: "(true)", note: nil)
    end
    given.each_cons(2) do |one, two|
      next if one.slice == two.slice

      from = one.location.start_offset
      between = node.slice.b[one.location.end_offset - node.location.start_offset...two.location.start_offset - node.location.start_offset]
      found << Place.new(kind: :arguments_swapped, from:, size: two.location.end_offset - from, text: two.slice + between.force_encoding(Encoding::UTF_8) + one.slice, note: nil)
    end
    values = given + all.grep(Prism::KeywordHashNode).flat_map(&:elements).grep(Prism::AssocNode).map(&:value).reject { _1.is_a?(Prism::ImplicitNode) }
    values.each do |value|
      put(found, :argument_class, value.location, other_class(value, random))
      put(found, :argument_nil, value.location, "nil") unless value.is_a?(Prism::NilNode)
    end
  end

  # The argument with the comma beside it, or the whole list with its
  # parentheses where it was the only one.
  def without(node, all, last)
    return [node.arguments.location, ""] if all.size == 1

    at = all.index(last)
    from, to = at.zero? ? [last.location.start_offset, all[1].location.start_offset] : [all[at - 1].location.end_offset, last.location.end_offset]
    [Prism::Location.new(node.location.send(:source), from, to - from), ""]
  end

  def other_class(value, random)
    own = case value
    when Prism::StringNode, Prism::InterpolatedStringNode then "\"text\""
    when Prism::IntegerNode then "42"
    when Prism::ArrayNode then "[1]"
    when Prism::SymbolNode then ":text"
    end
    (["\"text\"", "42", "[1]", ":text"] - [own]).sample(random: random)
  end

  def looser(node, found)
    return unless node.receiver && name?(node) && !splat?(node)

    name = node.name.to_s
    given = positional(node)
    if LOOSER.key?(name)
      put(found, :lookup_loosened, node.message_loc, LOOSER.fetch(name), name)
    elsif name == "find" && given.size == 1 && node.arguments.arguments.size == 1 && node.block.nil?
      from = node.message_loc.start_offset
      found << Place.new(kind: :lookup_loosened, from:, size: node.location.end_offset - from, text: "find_by(id: #{given.first.slice})", note: name)
    elsif name == "fetch" && given.size == 1 && node.arguments.arguments.size == 1 && node.block.nil? && node.call_operator_loc
      from = node.call_operator_loc.start_offset
      found << Place.new(kind: :lookup_loosened, from:, size: node.location.end_offset - from, text: "[#{given.first.slice}]", note: name)
    end
  end

  # The name a class gives itself is a definition, not a use, so a
  # constant that ends where one of `defined` does is left out.
  def others_in(node, names, defined, found)
    case node
    when Prism::ConstantReadNode, Prism::ConstantPathNode
      at = node.is_a?(Prism::ConstantPathNode) ? node.name_loc : node.location
      put(found, :constant_unknown, at, unknown(node.name.to_s, names)) unless defined.include?(at.end_offset)
    when Prism::InstanceVariableReadNode
      put(found, :ivar_unknown, node.location, "@#{unknown(node.name.to_s.delete_prefix("@"), names)}")
    when Prism::CallNode
      (node.arguments&.arguments || []).each { |argument| words_in(argument, names, found) }
    end
  end

  def words_in(argument, names, found)
    case argument
    when Prism::SymbolNode
      at = argument.value_loc
      put(found, :symbol_unknown, at, unknown(at.slice, names)) if at&.slice&.match?(/\A[a-z_]\w*[?!]?\z/)
    when Prism::ArrayNode
      argument.elements.each { words_in(_1, names, found) }
    when Prism::KeywordHashNode, Prism::HashNode
      argument.elements.grep(Prism::AssocNode).each do |pair|
        key = pair.key
        next unless key.is_a?(Prism::SymbolNode) && !pair.value.is_a?(Prism::ImplicitNode) && key.value_loc&.slice&.match?(/\A[a-z_]\w*\z/)

        put(found, :key_unknown, key.value_loc, unknown(key.value_loc.slice, names))
      end
    end
  end

  # What a test asks about: `a` in `a`, `a.present?`, `!a.nil?`; and
  # whether it holds where a value is there.
  def asked(test)
    case test
    when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then [test.slice, true]
    when Prism::ParenthesesNode
      body = test.body
      body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? asked(body.body.first) : nil
    when Prism::CallNode
      if test.name == :! && test.receiver
        inner = asked(test.receiver)
        inner && [inner[0], !inner[1]]
      elsif test.receiver && ASKS.include?(test.name) && test.arguments.nil?
        [test.receiver.slice, test.name == :present?]
      elsif test.arguments.nil? && test.block.nil? && name?(test) && !test.name.end_with?("?")
        [test.slice, true]
      end
    end
  end

  def guards_in(root, found)
    each_node(root) do |node|
      case node
      when Prism::AndNode
        subject, there = asked(node.left)
        put(found, :guard_removed, node.location, node.right.slice, "&&") if there && reads?(node.right.slice, subject)
      when Prism::OrNode
        plain = [Prism::StringNode, Prism::IntegerNode, Prism::ArrayNode, Prism::HashNode, Prism::SymbolNode, Prism::ConstantReadNode]
        put(found, :guard_removed, node.location, node.left.slice, "||") if plain.any? { node.right.is_a?(_1) }
      when Prism::IfNode, Prism::UnlessNode
        guard(node, found)
      end
    end
  end

  def guard(node, found)
    other = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
    subject, there = asked(node.predicate)
    return if other || subject.nil? || node.statements.nil?

    there = !there if node.is_a?(Prism::UnlessNode)
    if there
      put(found, :guard_removed, node.location, node.statements.slice, "condition") if reads?(node.statements.slice, subject)
    elsif node.statements.body.size == 1 && node.statements.body.first.is_a?(Prism::ReturnNode)
      put(found, :guard_removed, node.location, "", "early return")
    end
  end

  def reads?(text, subject)
    text.match?(/(?<![\w@])#{Regexp.escape(subject)}(?!\w)/)
  end

  # A read of a local, with another local of the same def that has its
  # value by then.
  def locals_in(root, random, found, seen = [])
    known = seen.dup
    walk = lambda do |node|
      case node
      when Prism::DefNode then return locals_in_scope(node, random, found, [])
      when Prism::BlockNode, Prism::LambdaNode then return locals_in_scope(node, random, found, known)
      when Prism::LocalVariableReadNode
        other = (known - [node.name.to_s]).sample(random: random)
        put(found, :local_mixed, node.location, other) if other
      end
      node.compact_child_nodes.each(&walk)
      known |= [node.name.to_s] if node.is_a?(Prism::LocalVariableWriteNode)
    end
    walk.call(root)
  end

  def locals_in_scope(node, random, found, seen)
    given = parameters(node)
    seen |= given
    node.parameters&.compact_child_nodes&.each { locals_in(_1, random, found, seen) }
    locals_in(node.body, random, found, seen) if node.body
  end

  def parameters(node)
    list = [] #: Array[String]
    each_node(node.parameters) do |one|
      list << one.name.to_s if one.is_a?(Prism::RequiredParameterNode) || one.is_a?(Prism::OptionalParameterNode) ||
        one.is_a?(Prism::RequiredKeywordParameterNode) || one.is_a?(Prism::OptionalKeywordParameterNode)
    end
    list
  end

  def results_in(root, found)
    each_node(root) do |node|
      next unless node.is_a?(Prism::DefNode) && node.end_keyword_loc && node.body.is_a?(Prism::StatementsNode)
      next if node.name == :initialize || node.name.end_with?("=")

      last = node.body.body.last
      found << Place.new(kind: :result_lost, from: last.location.end_offset, size: 0, text: "\nRails.logger.debug(\"done\")", note: nil)
    end
  end

  def put(found, kind, at, text, note = nil)
    found << Place.new(kind:, from: at.start_offset, size: at.length, text:, note:)
  end
end
