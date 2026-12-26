# frozen_string_literal: true

# Admitted: eval can write a local.

class User; end
class Guest; end

class Desk
  def notify(person)
    raise TypeError unless person.instance_of?(User)
    eval("person = Guest.new")
    person
  end
end

puts Desk.new.notify(User.new).class
