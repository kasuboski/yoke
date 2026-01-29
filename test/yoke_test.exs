defmodule YokeTest do
  use ExUnit.Case
  doctest Yoke

  test "greets the world" do
    assert Yoke.hello() == :world
  end
end
