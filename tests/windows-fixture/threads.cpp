#include "threads.h"

#include <mutex>
#include <thread>
#include <vector>

// counted starts some threads, each of which adds 1 to one sum `each` times under one mutex, and gives the sum.
int counted(int threads, int each) {
  std::mutex mutex;
  int sum = 0;
  std::vector<std::thread> running;
  for (int t = 0; t < threads; t++) {
    running.emplace_back([&] {
      for (int i = 0; i < each; i++) {
        std::lock_guard<std::mutex> hold(mutex);
        sum++;
      }
    });
  }
  for (auto &thread : running) thread.join();
  return sum;
}
