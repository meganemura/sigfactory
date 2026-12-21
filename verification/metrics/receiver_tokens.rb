# frozen_string_literal: true

require "ripper"

# Independent token check at a Prism-selected allocation and each receiver.
# Refuse unfamiliar delimiters rather than guess the top-level separators.
module ReceiverTokens
  extend self
  SKIP = %i[on_sp on_nl on_ignored_nl on_comment].freeze
  PAIRS = {on_embexpr_beg: :on_embexpr_end, on_lbrace: :on_rbrace, on_lparen: :on_rparen, on_lbracket: :on_rbracket}.freeze

  def inventory(source, start, finish)
    offsets = [0]
    source.each_line { |line| offsets << offsets.last + line.bytesize }
    tokens = Ripper.lex(source).filter_map do |(line, col), kind, text, _|
      at = offsets.fetch(line - 1) + col
      [kind, text, at] if at.between?(start, finish) && !SKIP.include?(kind)
    end
    first = tokens.shift
    last = tokens.pop
    return unless first && first == [:on_ident, first[1], start] && last == [:on_ident, first[1], finish]
    return unless tokens.shift(2).map { _1.take(2) } == [[:on_op, "="], [:on_lbracket, "["]]

    initial = []
    stack = [:on_rbracket]
    pending = true
    until stack.empty?
      token = tokens.shift or return
      kind, text, at = token
      return if %i[on_heredoc_beg on_tlambeg].include?(kind)
      if stack.one? && kind != :on_rbracket
        if pending
          return unless kind == :on_lbrace || (kind == :on_symbeg && text == ":")
          initial << [kind == :on_lbrace ? :hash : :symbol, at]
          pending = false
        elsif kind == :on_comma
          pending = true
        end
      end
      if PAIRS.key?(kind)
        stack << PAIRS.fetch(kind)
      elsif PAIRS.value?(kind)
        return unless stack.pop == kind
      end
    end

    pushes = []
    tokens.each_with_index do |(kind, text, _), i|
      next unless kind == :on_ident && text == first[1]
      return unless tokens[i+1, 2].map { _1.take(2) } == [[:on_period, "."], [:on_ident, "push"]]
      arg = tokens[i+3]
      arg = tokens[i+4] if arg&.first == :on_lparen
      return unless arg && arg.first == :on_label
      pushes << [:hash, arg.last]
    end
    [initial, pushes]
  end
end
