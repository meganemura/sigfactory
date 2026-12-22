class Crate
  def a
    box.open
  end
  def b
    return unless box
    later { box.open }
    self.box = nil
  end

  def c
    begin
      raise "x" unless box
    rescue
    end
    box.open
  end

  def d
    begin
      return unless box
    ensure
      box.open
    end
  end

  def e
    -> { return unless box }.call
    box.open
  end

  def f
    return unless box
    Crate.new.instance_exec { box.open }
  end
end
