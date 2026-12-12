// 只有在启用 LOCAL_LLAMA 的构建里才会被 SWIFT_OBJC_BRIDGING_HEADER 引用。
// 默认构建不读这个文件，所以缺少 llama 静态库也不会影响打包。
//
// 注意：这里直接用 "llama.h"，因为静态库构建时引用的是 llama.cpp/include 目录，
// 头文件就躺在 llama.cpp/include/llama.h（xcframework 才是 llama/llama.h 的布局）。
#import "llama.h"
