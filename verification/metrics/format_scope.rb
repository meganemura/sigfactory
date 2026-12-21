# frozen_string_literal: true

# Aggregate syntax screen. Dispatch, negotiation and branch results
# require independent evidence. No execution of target source.
require_relative "yield_scope"
require_relative "../lean/format_output"

module FormatScope
  def self.reason(method)
    return if method.receiver
    last = method.body
    return unless last.is_a?(Prism::StatementsNode)
    call = last.body.last
    return unless call.is_a?(Prism::CallNode) && !call.receiver && call.name == :respond_to &&
                  call.block.is_a?(Prism::BlockNode)
    return :preceding_statements unless last.body.one?
    return :parameters if method.parameters
    root = FormatOutput.parse(method.location.slice)
    return :parse_failure unless root
    return :candidate if FormatOutput.extract(root)
    :unsupported_registration_or_result
  rescue Parser::SyntaxError
    :parse_failure
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: format_scope.rb ROOT..." if ARGV.empty?
  ARGV.each do |root|
    puts JSON.generate(YieldScope.measure(root, classifier: FormatScope, unit: :terminal_respond_to))
  end
end
