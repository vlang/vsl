// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

// ============================================================================
// cuBLAS function declarations (v2 API — CUDA 10.1+)
// ============================================================================

// cublasCreate creates a cuBLAS handle.
fn C.cublasCreate_v2(handle &CublasHandle) CublasStatus

// cublasDestroy destroys a cuBLAS handle.
fn C.cublasDestroy_v2(handle CublasHandle) CublasStatus

// cublasSetStream sets the CUDA stream for cuBLAS operations.
fn C.cublasSetStream_v2(handle CublasHandle, streamId CudaStream) CublasStatus

// cublasGetStream gets the CUDA stream associated with a cuBLAS handle.
fn C.cublasGetStream_v2(handle CublasHandle, streamId &CudaStream) CublasStatus

// cublasSetPointerMode sets whether scalars are on host or device.
fn C.cublasSetPointerMode_v2(handle CublasHandle, mode CublasPointerMode) CublasStatus

// cublasGetPointerMode gets the current pointer mode.
fn C.cublasGetPointerMode_v2(handle CublasHandle, mode &CublasPointerMode) CublasStatus

// cublasDgemm performs double-precision matrix-matrix multiply.
// C = alpha * op(A) * op(B) + beta * C
// All matrices are column-major (cuBLAS convention).
// A is [m x k] if transa=N, [k x m] if transa=T
// B is [k x n] if transb=N, [n x k] if transb=T
// C is [m x n]
fn C.cublasDgemm_v2(handle CublasHandle, transa CublasOperation, transb CublasOperation, m int, n int, k int, alpha &f64, A &f64, lda int, B &f64, ldb int, beta &f64, C &f64, ldc int) CublasStatus

// cublasGemmEx supports signed INT8 inputs with exact INT32 accumulation.
fn C.cublasGemmEx(handle CublasHandle, transa CublasOperation, transb CublasOperation, m int, n int, k int, alpha &i32, A voidptr, a_type int, lda int, B voidptr, b_type int, ldb int, beta &i32, C voidptr, c_type int, ldc int, compute_type int, algo int) CublasStatus

// cublasDgemv performs double-precision matrix-vector multiply.
// y = alpha * op(A) * x + beta * y
fn C.cublasDgemv_v2(handle CublasHandle, trans CublasOperation, m int, n int, alpha &f64, A &f64, lda int, x &f64, incx int, beta &f64, y &f64, incy int) CublasStatus

// cublasDscal scales a vector by a scalar: x = alpha * x
fn C.cublasDscal_v2(handle CublasHandle, n int, alpha &f64, x &f64, incx int) CublasStatus

// cublasDaxpy adds scaled vector to another: y = alpha * x + y
fn C.cublasDaxpy_v2(handle CublasHandle, n int, alpha &f64, x &f64, incx int, y &f64, incy int) CublasStatus

// cublasDdgmm: C = diag(A) * B (no alpha/beta; legacy API on some distros).
fn C.cublasDdgmm(handle CublasHandle, side int, m int, n int, A &f64, lda int, B &f64, ldb int, C &f64, ldc int) CublasStatus

// ============================================================================
// CUDA Runtime functions (memory management)
// ============================================================================

// Define CUDA memcpy kind constants — matches enum cudaMemcpyKind in driver_types.h.
// Needed because the CUDA headers are not available at preprocessor check time with TCC.
#flag linux -Dcuda_memcpy_host_to_host=0 -Dcuda_memcpy_host_to_device=1 -Dcuda_memcpy_device_to_host=2 -Dcuda_memcpy_device_to_device=3 -Dcuda_memcpy_default=4
#flag linux -I/opt/cuda/include
#flag linux -Wl,-rpath,/opt/cuda/lib64
#flag darwin -Dcuda_memcpy_host_to_host=0 -Dcuda_memcpy_host_to_device=1 -Dcuda_memcpy_device_to_host=2 -Dcuda_memcpy_device_to_device=3 -Dcuda_memcpy_default=4
#flag darwin -I/usr/local/cuda/include

// cudaMalloc allocates memory on the device.
fn C.cudaMalloc(ptr &voidptr, size u64) int

// cudaFree frees device memory.
fn C.cudaFree(ptr voidptr) int

// cudaMallocHost allocates page-locked (pinned) host memory.
fn C.cudaMallocHost(ptr &voidptr, size u64) int

// cudaFreeHost frees page-locked (pinned) host memory.
fn C.cudaFreeHost(ptr voidptr) int

// cudaHostAlloc allocates page-locked host memory with allocation flags.
fn C.cudaHostAlloc(ptr &voidptr, size u64, flags u32) int

// cudaHostGetDevicePointer returns the device pointer mapped to pinned host memory.
fn C.cudaHostGetDevicePointer(pDevice &voidptr, pHost voidptr, flags u32) int

// cudaMemcpy copies memory between host and device.
// kind: 0=host-to-host, 1=host-to-device, 2=device-to-host, 3=device-to-device, 4=default
fn C.cudaMemcpy(dst voidptr, src voidptr, size u64, kind int) int

// cudaMemcpyAsync copies memory asynchronously on the specified stream.
fn C.cudaMemcpyAsync(dst voidptr, src voidptr, size u64, kind int, stream CudaStream) int

// cudaStreamCreate creates a new asynchronous CUDA stream.
fn C.cudaStreamCreate(stream &CudaStream) int

// cudaStreamDestroy destroys an asynchronous CUDA stream.
fn C.cudaStreamDestroy(stream CudaStream) int

// cudaStreamSynchronize waits for all operations in a CUDA stream to complete.
fn C.cudaStreamSynchronize(stream CudaStream) int

// cudaMemGetInfo returns free and total device memory in bytes.
fn C.cudaMemGetInfo(free &u64, total &u64) int

// cudaGetDevice returns the active CUDA device ordinal for the current thread.
fn C.cudaGetDevice(device &int) int

// cudaGetErrorString returns the string representation of a CUDA runtime error code.
fn C.cudaGetErrorString(err int) &char

// cuda_memcpy_host_to_host indicates a host-to-host transfer (cudaMemcpyHostToHost).
pub const cuda_memcpy_host_to_host = 0
// cuda_memcpy_host_to_device indicates a host-to-device transfer (cudaMemcpyHostToDevice).
pub const cuda_memcpy_host_to_device = 1
// cuda_memcpy_device_to_host indicates a device-to-host transfer (cudaMemcpyDeviceToHost).
pub const cuda_memcpy_device_to_host = 2
// cuda_memcpy_device_to_device indicates a device-to-device transfer (cudaMemcpyDeviceToDevice).
pub const cuda_memcpy_device_to_device = 3
// cuda_memcpy_default infers transfer direction from unified virtual addressing (cudaMemcpyDefault).
pub const cuda_memcpy_default = 4

// ============================================================================
// CUDA Runtime device management
// ============================================================================

// cuInit initializes the CUDA driver API.
fn C.cuInit(flags int) int

// cuDeviceGetCount returns the number of CUDA-capable devices.
fn C.cuDeviceGetCount(count &int) int

// cuDeviceGet returns the device handle for the given index.
fn C.cuDeviceGet(device &int, ordinal int) int

// cuDeviceGetName returns the device name as a null-terminated string.
fn C.cuDeviceGetName(name &char, len int, device int) int

// cuDeviceGetAttribute returns attribute information about the device.
fn C.cuDeviceGetAttribute(pi &int, attrib int, device int) int

// cuCtxCreate creates a CUDA context for the device.
fn C.cuCtxCreate(ctx &CudaContext, flags int, device int) int

// cuCtxDestroy destroys a CUDA context.
fn C.cuCtxDestroy(ctx CudaContext) int

// cuCtxSetCurrent sets the current context for the calling thread.
fn C.cuCtxSetCurrent(ctx CudaContext) int

// cuModuleLoadData loads a PTX/cubin image (NUL-terminated for PTX) into the current context.
fn C.cuModuleLoadData(module_ &voidptr, image voidptr) int

// cuModuleGetFunction looks up a kernel entry point in a loaded module.
fn C.cuModuleGetFunction(hfunc &voidptr, module_ voidptr, name &char) int

// cuModuleUnload unloads a module.
fn C.cuModuleUnload(module_ voidptr) int

// cuLaunchKernel launches a kernel on a stream.
fn C.cuLaunchKernel(f voidptr, gx u32, gy u32, gz u32, bx u32, by u32, bz u32, shared_bytes u32, stream voidptr, params &voidptr, extra &voidptr) int

// cudaSetDevice sets the active CUDA device for the runtime API.
fn C.cudaSetDevice(device int) int

// ============================================================================
// cuDNN function declarations (v9 API)
// ============================================================================

// cudnnCreate creates a cuDNN handle.
fn C.cudnnCreate(handle &CudnnHandle) CudnnStatus

// cudnnDestroy destroys a cuDNN handle.
fn C.cudnnDestroy(handle CudnnHandle) CudnnStatus

// cudnnSetStream sets the CUDA stream for cuDNN operations.
fn C.cudnnSetStream(handle CudnnHandle, streamId CudaStream) CudnnStatus

// cudnnGetStream gets the CUDA stream associated with a cuDNN handle.
fn C.cudnnGetStream(handle CudnnHandle, streamId &CudaStream) CudnnStatus

// cudnnCreateTensorDescriptor creates a tensor descriptor.
fn C.cudnnCreateTensorDescriptor(tensorDesc &&CudnnTensorDescriptor) CudnnStatus

// cudnnDestroyTensorDescriptor destroys a tensor descriptor.
fn C.cudnnDestroyTensorDescriptor(tensorDesc CudnnTensorDescriptor) CudnnStatus

// cudnnSetTensor4dDescriptor sets a 4D tensor descriptor.
// layout must be CUDNN_TENSOR_NCHW (row-major in VSL).
// dataType must be CUDNN_DATA_TYPE_DOUBLE for f64.
fn C.cudnnSetTensor4dDescriptor(tensorDesc CudnnTensorDescriptor, layout CudnnTensorFormat, dataType CudnnDataType, n int, c int, h int, w int) CudnnStatus

// cudnnSetTensor4dDescriptorEx sets a 4D tensor descriptor with strides.
fn C.cudnnSetTensor4dDescriptorEx(tensorDesc CudnnTensorDescriptor, dataType CudnnDataType, n int, c int, h int, w int, nStride int, cStride int, hStride int, wStride int) CudnnStatus

// cudnnGetTensor4dDescriptor gets the parameters of a 4D tensor descriptor.
fn C.cudnnGetTensor4dDescriptor(tensorDesc CudnnTensorDescriptor, dataType &CudnnDataType, n &int, c &int, h &int, w int, nStride &int, cStride &int, hStride &int, wStride &int) CudnnStatus

// cudnnCreateActivationDescriptor creates an activation descriptor.
fn C.cudnnCreateActivationDescriptor(activationDesc &&CudnnActivationDescriptor) CudnnStatus

// cudnnDestroyActivationDescriptor destroys an activation descriptor.
fn C.cudnnDestroyActivationDescriptor(activationDesc CudnnActivationDescriptor) CudnnStatus

// cudnnSetActivationDescriptor sets an activation descriptor.
fn C.cudnnSetActivationDescriptor(activationDesc CudnnActivationDescriptor, mode CudnnActivationMode, reluInfOrNanMode int, reluLowerClip f64) CudnnStatus

// cudnnActivationForward performs a forward activation.
// y = activation(x)
fn C.cudnnActivationForward(handle CudnnHandle, activationDesc CudnnActivationDescriptor, alpha &f64, xDesc CudnnTensorDescriptor, x &f64, beta &f64, yDesc CudnnTensorDescriptor, y &f64) CudnnStatus

// cudnnSoftmaxForward performs softmax forward.
// y = softmax(x)
fn C.cudnnSoftmaxForward(handle CudnnHandle, algo CudnnSoftmaxAlgorithm, mode CudnnSoftmaxMode, alpha &f64, xDesc CudnnTensorDescriptor, x &f64, beta &f64, yDesc CudnnTensorDescriptor, y &f64) CudnnStatus

// cudnnCreateFilterDescriptor creates a filter descriptor.
fn C.cudnnCreateFilterDescriptor(filterDesc &&CudnnFilterDescriptor) CudnnStatus

// cudnnDestroyFilterDescriptor destroys a filter descriptor.
fn C.cudnnDestroyFilterDescriptor(filterDesc CudnnFilterDescriptor) CudnnStatus

// cudnnSetFilter4dDescriptor sets a 4D filter descriptor.
// format must be CUDNN_TENSOR_NCHW.
fn C.cudnnSetFilter4dDescriptor(filterDesc CudnnFilterDescriptor, dataType CudnnDataType, layout CudnnTensorFormat, k int, c int, h int, w int) CudnnStatus

// cudnnCreateConvolutionDescriptor creates a convolution descriptor.
fn C.cudnnCreateConvolutionDescriptor(convDesc &&CudnnConvolutionDescriptor) CudnnStatus

// cudnnDestroyConvolutionDescriptor destroys a convolution descriptor.
fn C.cudnnDestroyConvolutionDescriptor(convDesc CudnnConvolutionDescriptor) CudnnStatus

// cudnnSetConvolution2dDescriptor sets a 2D convolution descriptor.
fn C.cudnnSetConvolution2dDescriptor(convDesc CudnnConvolutionDescriptor, padH int, padW int, vertStride int, horizStride int, dilationH int, dilationW int, mode int, computeType CudnnDataType) CudnnStatus

// cudnnGetConvolution2dDescriptor gets the parameters of a 2D convolution descriptor.
fn C.cudnnGetConvolution2dDescriptor(convDesc CudnnConvolutionDescriptor, padH &int, padW &int, vertStride &int, horizStride &int, dilationH &int, dilationW &int, mode &int) CudnnStatus

// cudnnGetConvolution2dForwardOutputDim gets the output dimensions of a convolution.
fn C.cudnnGetConvolution2dForwardOutputDim(convDesc CudnnConvolutionDescriptor, inputTensorDesc CudnnTensorDescriptor, filterDesc CudnnFilterDescriptor, n &int, c &int, h &int, w &int) CudnnStatus

// cudnnFindConvolutionForwardAlgorithm finds the best convolution algorithm.
fn C.cudnnFindConvolutionForwardAlgorithm(handle CudnnHandle, xDesc CudnnTensorDescriptor, wDesc CudnnFilterDescriptor, convDesc CudnnConvolutionDescriptor, yDesc CudnnTensorDescriptor, requestedAlgoCount int, returnedAlgoCount &int, perfResults &CudnnConvolutionFwdAlgoPerf) CudnnStatus

// cudnnGetConvolutionForwardAlgorithm_v7 gets the available convolution algorithms.
fn C.cudnnGetConvolutionForwardAlgorithm_v7(handle CudnnHandle, xDesc CudnnTensorDescriptor, wDesc CudnnFilterDescriptor, convDesc CudnnConvolutionDescriptor, yDesc CudnnTensorDescriptor, requestedAlgoCount int, returnedAlgoCount &int, algo &CudnnConvolutionFwdAlgo) CudnnStatus

// cudnnGetConvolutionForwardWorkspaceSize returns workspace bytes for forward conv.
fn C.cudnnGetConvolutionForwardWorkspaceSize(handle CudnnHandle, xDesc CudnnTensorDescriptor, wDesc CudnnFilterDescriptor, convDesc CudnnConvolutionDescriptor, yDesc CudnnTensorDescriptor, algo CudnnConvolutionFwdAlgo, sizeInBytes &uint) CudnnStatus

// cudnnConvolutionForward performs a forward convolution.
// y = alpha * conv(x, filter) + beta * y
fn C.cudnnConvolutionForward(handle CudnnHandle, alpha &f64, xDesc CudnnTensorDescriptor, x &f64, wDesc CudnnFilterDescriptor, w &f64, convDesc CudnnConvolutionDescriptor, algo CudnnConvolutionFwdAlgo, workSpace voidptr, workSpaceSizeInBytes int, beta &f64, yDesc CudnnTensorDescriptor, y &f64) CudnnStatus

fn C.cudnnGetConvolutionBackwardDataWorkspaceSize(handle CudnnHandle, wDesc CudnnFilterDescriptor, dyDesc CudnnTensorDescriptor, convDesc CudnnConvolutionDescriptor, dxDesc CudnnTensorDescriptor, algo CudnnConvolutionBwdDataAlgo, sizeInBytes &uint) CudnnStatus

fn C.cudnnConvolutionBackwardData(handle CudnnHandle, alpha &f64, wDesc CudnnFilterDescriptor, w &f64, dyDesc CudnnTensorDescriptor, dy &f64, convDesc CudnnConvolutionDescriptor, algo CudnnConvolutionBwdDataAlgo, workSpace voidptr, workSpaceSizeInBytes int, beta &f64, dxDesc CudnnTensorDescriptor, dx &f64) CudnnStatus

fn C.cudnnGetConvolutionBackwardFilterWorkspaceSize(handle CudnnHandle, xDesc CudnnTensorDescriptor, dyDesc CudnnTensorDescriptor, convDesc CudnnConvolutionDescriptor, dwDesc CudnnFilterDescriptor, algo CudnnConvolutionBwdFilterAlgo, sizeInBytes &uint) CudnnStatus

fn C.cudnnConvolutionBackwardFilter(handle CudnnHandle, alpha &f64, xDesc CudnnTensorDescriptor, x &f64, dyDesc CudnnTensorDescriptor, dy &f64, convDesc CudnnConvolutionDescriptor, algo CudnnConvolutionBwdFilterAlgo, workSpace voidptr, workSpaceSizeInBytes int, beta &f64, dwDesc CudnnFilterDescriptor, dw &f64) CudnnStatus

// cudnnCreateTensorDescriptorFromDescriptor is a helper to get descriptor from plan.
fn C.cudnnCreateTensorDescriptorFromDescriptor(descriptor CudnnTensorDescriptor, data []f64) CudnnStatus

// ============================================================================
// cuDNN Layer Normalization (cuDNN 9.x)
// ============================================================================

// cudnnLayerNormForward performs layer normalization forward.
// y = gamma * (x - mean) / sqrt(variance + epsilon) + beta
fn C.cudnnLayerNormForward(handle CudnnHandle, normDesc CudnnTensorDescriptor, normAlpha &f64, normBeta &f64, xDesc CudnnTensorDescriptor, x &f64, epsilon f64, gamma &f64, beta &f64, yDesc CudnnTensorDescriptor, y &f64, mean &f64, invVariance &f64) CudnnStatus

// ============================================================================
// CUDA Runtime types (needed for stream management)
// ============================================================================

// CudaStream is an opaque CUDA stream handle.
pub type CudaStream = voidptr

// CudnnConvolutionFwdAlgoPerf holds performance results for convolution algorithms.
type CudnnConvolutionFwdAlgoPerf = voidptr

// CudaContext is an opaque CUDA context (driver API handle).
type CudaContext = voidptr

// char is used for C strings in driver API.
type CChar = u8
