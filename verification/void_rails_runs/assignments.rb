# frozen_string_literal: true

# Ways to write an assignment and what takes its value. The setters end with a value of another
# class, so a checker that took it for the value of the assignment would refuse the calls here.
# With `void` on the setters in RBS, Steep and scarp refuse nothing in this file.
class Shop
  def name=(value)
    @names = [value]
    unseen(value)
  end

  def []=(key, value)
    unseen(key)
    unseen(value)
  end

  def size=(value)
    unseen(value)
  end

  attr_writer :kind

  def self.mode=(value)
    unseen(value)
  end

  def unseen(value) = eval("value")
  def self.unseen(value) = eval("value")

  def one = (self.name = 1).succ
  def two = self.name = 1
  def three = two.succ
  def four = (self[1] = 2).succ
  def five = (self.name = 1, 2).first
  def six(list) = (self.name = *list)
  def seven = [self.name = "a"].first.upcase
  def eight
    a = self.name = 1
    a.succ
  end
  def nine
    a = b = self.name = "x"
    a.upcase + b.upcase
  end
  def ten
    if (self.name = 1)
      2
    end
  end
  def eleven = [1].each { |x| self.name = x }
  def twelve = [1].map { |x| self.name = x }
  def thirteen
    return self.name = 1
  end
  def fourteen = say(self.name = 1).succ
  def say(value) = value
  def fifteen(shop) = (shop&.name = 1)
  def sixteen
    self.name, other = 1, 2
    other
  end
  def seventeen = (self.name, _ = 1, 2).first
  def eighteen
    for self.name in [1, 2] do end
  end
  def nineteen
    self.size = 1
    2
  end
  def twenty = (Shop.mode = 3).succ
  def twentyone = (self.kind = 3).succ
  def twentytwo = (self.name=(1)).succ
  def twentythree = -> { self.name = 1 }.call.succ
  def twentyfour = "#{self.name = 1}".size
  def twentyfive = (self.name = 1 rescue 2).succ
  def twentysix = (self.name = raise rescue 2).succ
  def twentyseven
    begin
      raise "a"
    rescue => self.name
      3
    end
  end
  def twentyeight = ({ a: 1 } => { a: Integer => x }; self.name = x)
end
