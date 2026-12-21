# frozen_string_literal: true

require_relative "format_scope"

# Paired syntax experiment. Supply a placeholder for every call result
# to isolate the registration gate from missing Scarp rows.
module FormatRegistration
  RULE = Sigfactory::FormatArms

  def self.category(terminal)
    _, params, statements = terminal.children
    name = RULE.block_parameter(params)
    arms = statements.type == :begin ? statements.children : [statements]
    selectors = arms.map do |arm|
      call = arm
      if arm.type == :block
        call, args, body = arm.children
        return :variant unless args.children.empty?
        return :reuse if RULE.names?(body, name)
      end
      return :indirect unless RULE.format_call?(call, name)
      return :arguments unless call.children.size == 2
      call.children[1]
    end
    return :base if (selectors - %i[html json any]).empty?
    return :rss if (selectors - %i[html json any rss]).empty?
    return :svg if (selectors - %i[html json any rss svg]).empty?
    return :custom if (selectors - %i[html json any rss svg md turbo_stream]).empty?
    :other_selector
  end

  def self.reason(method)
    return unless FormatScope.reason(method)
    root = FormatOutput.parse(method.location.slice)
    return :unparsed unless root&.type == :def
    body = root.children.last
    terminal = body
    terminal = terminal.children.last while terminal.type == :begin
    return :unsupported unless terminal.type == :block
    target = RULE.place(terminal.children.first)
    fake = ->(key) { key == target ? ["untyped", [RULE::MIME_RESPONDS]] : ["::Object", []] }
    return :unsupported unless RULE.type(body, fake, %i[raise fail])
    category(terminal)
  rescue Parser::SyntaxError
    :unparsed
  end
end

if $PROGRAM_NAME == __FILE__
  abort "pass target roots" if ARGV.empty?
  ARGV.each do |root|
    puts JSON.generate(YieldScope.measure(root, classifier: FormatRegistration, unit: :terminal_respond_to))
  end
end
