# frozen_string_literal: true

# The two forms of Active Support that run a string as the receiver of a
# delegation. It needs the activesupport gem and no app:
#
#   ruby PATH/delegate_forms.rb A3
#   ruby PATH/delegate_forms.rb A4
require "active_support"
require "active_support/core_ext/module/delegation"
class Hole
  KEPT = 90
  def self.kept = KEPT
end
case ARGV[0]
when "A3"
  class W
    delegate :to_s, to: "Hole.const_set(:KEPT, :late)", prefix: :boom
  end
  W.new.boom_to_s
when "A4"
  class W
    delegate_missing_to "Hole.const_set(:KEPT, :late)"
  end
  W.new.anything rescue nil
end
puts "#{ARGV[0]} (activesupport #{ActiveSupport.version}): => #{Hole.kept.inspect} (#{Hole.kept.class})"
