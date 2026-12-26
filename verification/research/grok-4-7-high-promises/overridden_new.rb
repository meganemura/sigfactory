# frozen_string_literal: true

# UserG.new need not return a UserG.

class UserG; end
class GuestG; end

class WeirdG < UserG
  def self.new = GuestG.allocate
end

puts WeirdG.new.class
