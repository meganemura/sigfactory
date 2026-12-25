# What Steep takes as untyped without a look inside, such as a branch of
# `case ... in`, and a condition inside a condition, which Steep takes for a
# bool. A type that leaves out a value from there does not hold it.
CASES = [
  ["return in a pattern branch", "class Q\n  def get(v = 1)\n    case v\n    in Integer then return 1\n    else nil\n    end\n    \"s\"\n  end\nend", "Q.new.get"],
  ["return below a condition in a pattern branch", "class Q\n  def get(v = 1)\n    case v\n    in Integer\n      return :one if v == 1\n    else nil\n    end\n    \"s\"\n  end\nend", "Q.new.get"],
  ["return in the else of a pattern", "class Q\n  def get(v = 1)\n    case v\n    in String then nil\n    else return 1\n    end\n    \"s\"\n  end\nend", "Q.new.get"],
  ["instance variable written in a pattern branch", "class Q\n  def initialize\n    @x = \"s\"\n  end\n  def set(v)\n    case v\n    in Integer then @x = 1\n    else nil\n    end\n    self\n  end\n  def get = @x\nend", "Q.new.set(1).get"],
  ["local written in a pattern branch", "class Q\n  def get(v = 1)\n    x = \"s\"\n    case v\n    in Integer then x = 1\n    else nil\n    end\n    x\n  end\nend", "Q.new.get"],
  ["or-write in a pattern branch", "class Q\n  def set(v)\n    case v\n    in Integer then @x ||= 1\n    else nil\n    end\n    self\n  end\n  def get\n    @x ||= \"s\"\n  end\nend", "Q.new.set(1).get"],
  ["next of a block in a pattern branch", "class Q\n  def get\n    [1].map do |v|\n      case v\n      in Integer then next 1\n      else nil\n      end\n      \"s\"\n    end\n  end\nend", "Q.new.get"],
  ["argument passed from a pattern branch", "class Q\n  def get(v = 1)\n    keep(\"s\")\n    case v\n    in Integer then keep(1)\n    else nil\n    end\n  end\n  private\n  def keep(w) = w\nend", "Q.new.get", "Q#keep"],
  ["and in an or in an or", "class Q\n  def get(a = false, b = false, c = true)\n    a || (b || (c && 1))\n  end\nend", "Q.new.get"],
  ["return of a call in a pattern branch", "class Q\n  def get(x)\n    case x\n    in Integer then return x.to_s.size\n    in Symbol then nil\n    end\n    \"s\"\n  end\nend", "Q.new.get(1)"],
  ["return of a block in a pattern branch", "class Q\n  def get(x)\n    case x\n    in Symbol then [1].each { return 2 }\n    end\n    \"s\"\n  end\nend", "Q.new.get(:a)"],
  ["instance variable written in a pattern and below it", "class Q\n  def set(x)\n    case x\n    in Integer then @kept = 1\n    in Symbol then nil\n    end\n    @kept = \"s\" if x == :b\n    self\n  end\n  def get = @kept\nend", "Q.new.set(1).get"],
  ["instance variable written in a pattern in initialize", "class Q\n  def initialize(x)\n    @kept = \"s\"\n    case x\n    in Integer then @kept = 1\n    in Symbol then nil\n    end\n  end\n  def get = @kept\nend", "Q.new(1).get"],
  ["and in an or in an or, each may be nil", "class Q\n  def get\n    v = [\"s\", nil].last\n    v || (v || ([:a, nil].first && 1))\n  end\nend", "Q.new.get"],
  ["or in an and in an and, each may be nil", "class Q\n  def get\n    v = [\"s\", nil].first\n    v && (v && ([:a, nil].last || 1))\n  end\nend", "Q.new.get"]
]
