# frozen_string_literal: true

# After a passing instance_of? check, the local is rewritten.

class UserF; end
class GuestF; end

class DeskF
  def notify(person)
    raise TypeError unless person.instance_of?(UserF)
    binding.local_variable_set(:person, GuestF.new)
    person
  end
end

got = DeskF.new.notify(UserF.new)
puts got.class
