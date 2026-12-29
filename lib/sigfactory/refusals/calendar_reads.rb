# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../trees"

module Sigfactory
  # A temporal key can keep an integer. Immediately after writing a
  # time, ask the checker about the same read without that alternative.
  # Keep nil, the other alternatives and the entire call on the result.
  module CalendarReads
    #: (Diagnostic) -> bool
    def self.candidate?(row)
      row.id == "Ruby::NoMethod" && row.message.include?("::Integer") && row.message.include?("::ActiveSupport::TimeWithZone")
    end

    # Each read gets a fresh local. Only a standalone
    # call on the next statement can have this local proof.
    #: (String, Array[Diagnostic], Array[Parameters::Call], Facts) -> [String, Array[Diagnostic]]?
    def self.recheck(text, rows, calls, facts)
      return if text.include?("__sigfactory_calendar_value")

      changes = [] #: Array[[Prism::CallNode, Diagnostic]]
      Trees.nodes(Trees.parse(text).value).each do |node|
        next unless node.is_a?(Prism::StatementsNode)
        node.body.each_cons(2) do |pair|
          write, use = pair
          next unless write.is_a?(Prism::CallNode) && use.is_a?(Prism::CallNode)
          read = use.receiver
          next unless read.is_a?(Prism::CallNode) && !read.arguments && !read.block
          local = read.receiver
          next unless local.is_a?(Prism::LocalVariableReadNode) && local.depth.zero?
          target = write.receiver
          next unless target.is_a?(Prism::LocalVariableReadNode) && target.name == local.name && target.depth.zero?
          line = use.location.start_line
          next unless use.location.end_line == line && write.location.end_line < line
          matches = rows.select { _1.line == line }
          next unless matches.size == 1
          row = matches.fetch(0)
          next unless candidate?(row) && row.column == read.location.start_column
          next unless known?(calls, facts, write, read)

          changes << [read, row]
        end
      end
      return if changes.empty?

      copy = text.dup
      changes.sort_by { |read, _| read.location.start_offset }.reverse_each do |read, row|
        value = "__sigfactory_calendar_value_#{row.line}"
        narrowed = "((#{value} = #{read.slice}); #{value}.is_a?(::Integer) ? raise : #{value})"
        copy.bytesplice(read.location.start_offset, read.location.length, narrowed)
      end
      [copy, changes.map(&:last)]
    end

    #: (Array[Parameters::Call], Facts, Prism::CallNode, Prism::CallNode) -> bool
    def self.known?(calls, facts, write, read)
      return false unless write.name == :attributes= && !write.block && !write.safe_navigation? && !read.safe_navigation?

      hash = write.arguments&.arguments&.first
      return false unless hash.is_a?(Prism::HashNode) && hash.elements.size.between?(1, 2)
      last = hash.elements.last
      return false unless last.is_a?(Prism::AssocNode) && last.key.is_a?(Prism::SymbolNode)
      field = read.name.to_s
      return false unless last.key.unescaped == field && field != "id"
      if hash.elements.size == 2
        first = hash.elements.first
        return false unless first.is_a?(Prism::AssocNode) && first.key.is_a?(Prism::SymbolNode) &&
          first.key.unescaped == "id" && first.value.is_a?(Prism::IntegerNode)
      end

      clock = last.value
      return false unless clock.is_a?(Prism::CallNode) && clock.name == :now && !clock.arguments && !clock.block && clock.receiver&.slice == "Time"

      getter = answer(calls, read)
      setter = answer(calls, write)
      now = answer(calls, clock)
      return false unless getter && setter && now && now.reached == ["::Time.now"] && now.gives == "::Time"
      return false unless setter.reached == ["::ActiveModel::AttributeAssignment#attributes="] && setter.receiver_type == getter.receiver_type

      owner = getter.receiver_type.to_s[/\A\(::([\w:]+) & ::\1::_Unsaved\)\z/, 1] or return false
      return false unless getter.reached == ["::#{owner}##{field}"]

      model = facts.model(owner) or return false
      return false unless model.primary_key == field && !model.aliases.key?(field) && !model.aliases.key?("id")
      return false unless model.key_attribute&.reads.to_s.start_with?("::ActiveSupport::TimeWithZone | ::Integer")

      path = %W[attributes= sanitize_for_mass_assignment _assign_attributes _assign_attribute public_send id= #{field}= #{field} _write_attribute _read_attribute]
      path.none? { model.replaced.key?(_1) || model.unsaved.defined.key?(_1) }
    end

    #: (Array[Parameters::Call], Prism::CallNode) -> Parameters::Call?
    def self.answer(calls, node)
      matches = calls.select { _1.line == node.location.start_line && _1.name == node.name.to_s }
      matches.first if matches.size == 1 && matches.first&.kind == "typed"
    end
  end
end
