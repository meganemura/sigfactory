# frozen_string_literal: true

# Read code replaces notify. The original promise no longer describes the run.

class UserD; end
class GuestD; end

class DeskD
  def notify(person) = person
end

DeskD.define_method(:notify) { |_person| GuestD.new }
got = DeskD.new.notify(UserD.new)
puts "define_method: arg=UserD gave=#{got.class}"

class GuestQ; end

class DeskQ
  def notify(person) = person
end

DeskQ.class_eval do
  def notify(person) = person
end

got = DeskQ.new.notify(GuestQ.new)
puts "class_eval: arrived=#{got.class}"

class UserE; end
class GuestE; end

class DeskE
  def notify(person)
    raise TypeError unless person.is_a?(UserE)
    person
  end
end

DeskE.prepend(Module.new do
  def notify(person) = person
end)

got = DeskE.new.notify(GuestE.new)
puts "prepend: arrived=#{got.class}"
