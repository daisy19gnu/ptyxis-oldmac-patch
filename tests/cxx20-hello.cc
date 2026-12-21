// cxx20-hello.cc - a small C++20 program for the cross toolchain: span,
// concepts, optional, string formatting through iostream, an exception
// thrown and caught across a function boundary, and a static object with a
// destructor.  Prints "cxx20-hello ok 15" and exits 0 when all work.
#include <concepts>
#include <iostream>
#include <optional>
#include <span>
#include <stdexcept>
#include <string>
#include <vector>

template <std::integral T>
static T sum (std::span<const T> s)
{
  T t = 0;
  for (T v : s)
    t += v;
  return t;
}

static std::optional<int> parse (const std::string &s)
{
  if (s.empty ())
    throw std::invalid_argument ("empty");
  return std::stoi (s);
}

struct Global { ~Global () { std::cout.flush (); } } global;

int main ()
{
  std::vector<int> v { 1, 2, 3, 4, 5 };
  int caught = 0;
  try { parse (""); } catch (const std::invalid_argument &) { caught = 1; }
  std::optional<int> n = parse ("0");
  if (!caught || !n || *n != 0)
    return 1;
  std::cout << "cxx20-hello ok " << sum<int> (v) << std::endl;
  return 0;
}
