# frozen_string_literal: true

# A refinement makes GuestH#is_a?(UserH) true in this file.

class UserH; end
class GuestH; end

module RefineH
  refine GuestH do
    def is_a?(mod)
      mod == UserH || super
    end
  end
end

using RefineH

class DeskH
  def notify(person)
    raise TypeError unless person.is_a?(UserH)
    person
  end
end

got = DeskH.new.notify(GuestH.new)
puts "arrived=#{got.class} is_a_UserH=#{got.is_a?(UserH)}"
