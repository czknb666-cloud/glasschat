// 只有在启用 LOCAL_LLAMA 的构建里才会被 SWIFT_OBJC_BRIDGING_HEADER 引用。
// 默认构建不读这个文件，所以缺少 llama.xcframework 也不会影响打包。
#import <llama/llama.h>
