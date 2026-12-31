# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

class LookupTrial < Sigfactory::Semantics::Translator
  def initialize(policy:, **options)
    @policy = policy
    super(**options)
  end

  private

  def translate_call(node, nesting)
    if @defined_methods.include?(node.name) && hold?(node) && (reason = core_meta_reason(node))
      return record_havoc(reason, node)
    end
    super
  end

  def hold?(node)
    case @policy
    when :all then true
    when :single then node.arguments && node.name == :method
    when :pair then node.arguments && %i[method public_method].include?(node.name)
    else raise ArgumentError
    end
  end
end

GAMMA = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated].freeze
POLICIES = %i[original single pair all].freeze

def translator(policy, gamma)
  return Sigfactory::Semantics::Translator.new(hypotheses: gamma) if policy == :original

  LookupTrial.new(policy: policy, hypotheses: gamma)
end
