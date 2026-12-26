# frozen_string_literal: true

# A Guest redefines is_a? so the User check passes.

class UserA; end

class GuestA
  def is_a?(mod)
    mod == UserA || super
  end
end

class DeskA
  def notify(person)
    raise TypeError, "promised UserA" unless person.is_a?(UserA)
    person
  end
end

got = DeskA.new.notify(GuestA.new)
puts got.class
puts "is_a?(UserA)=#{got.is_a?(UserA)} instance_of?(UserA)=#{got.instance_of?(UserA)}"
