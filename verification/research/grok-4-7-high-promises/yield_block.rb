# frozen_string_literal: true

# Admitted: there are no blocks. yield hands a Guest to a block that
# calls notify.

class Guest; end

class Desk
  def notify(person) = person
end

class Wrapper
  def around
    yield Guest.new
  end
end

desk = Desk.new
got = Wrapper.new.around { |person| desk.notify(person) }
puts got.class
