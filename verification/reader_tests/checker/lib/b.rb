class Pin
  def r1
    return unless box && box&.open
    box.open
  end
  def r2 = (box && boxed?) && box.open
  def r3 = (box && boxed?) ? box.open : nil
  def r4
    begin
      raise "x" unless box && box&.open
    rescue
    end
    box.open
  end
  def r5
    if rand > 1 then return unless box && boxed? end
    box.open
  end
  def r6
    [1].each { return unless box && boxed? }
    box.open
  end
  def r7
    loop { break unless box && boxed? }
    box.open
  end
  def r8 = !(box && boxed?) || box.open
  def r9 = (box && boxed?) || box.open
end
