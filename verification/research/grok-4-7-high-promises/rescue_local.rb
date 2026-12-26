# frozen_string_literal: true

# Admitted: a write in rescue can change a local.

class User; end
class Guest; end

class Desk
  def notify(person)
    raise TypeError unless person.instance_of?(User)
    begin
      raise "x"
    rescue
      person = Guest.new
    end
    person
  end
end

puts Desk.new.notify(User.new).class
