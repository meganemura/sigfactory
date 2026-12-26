# frozen_string_literal: true

class UserT; end

class GuestT
  def is_a?(mod)
    mod == UserT || super
  end
end

person = GuestT.new
raise unless person.is_a?(UserT)
puts "arrived=#{person.class} is_a_User=#{person.is_a?(UserT)}"
