# frozen_string_literal: true

require_relative "format_obligations"

# Syntax only. A final send need not execute or resolve to Action Pack.
module FormatBodies
  def self.kind(arm)
    return :bare unless arm.type == :block
    _, params, body = arm.children
    return :params unless params.children.empty?
    return :literal unless body
    body = body.children.last while body&.type == :begin
    return :literal if !body || %i[str nil].include?(body.type)
    return :control if %i[if case and or return rescue ensure].include?(body.type)
    return :other unless body.type == :send
    receiver, name = body.children
    return name if !receiver && %i[head redirect_to render].include?(name)
    :other_send
  end

  def self.reason(method)
    return unless FormatObligations.reason(method).to_s.end_with?("/other_body")
    body = FormatOutput.parse(method.location.slice).children.last
    terminal = body.type == :begin ? body.children.last : body
    block = terminal.children.last
    arms = block.type == :begin ? block.children : [block]
    arms.map { kind(_1) }.uniq.sort.join("+").to_sym
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: format_bodies.rb ROOT..." if ARGV.empty?
  ARGV.each do |root|
    puts JSON.generate(YieldScope.measure(root, classifier: FormatBodies, unit: :other_body))
  end
end
