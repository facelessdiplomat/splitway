//go:build !ios

package main

/*
#cgo CFLAGS: -I${SRCDIR}/../../CInterface
#include "TunnelCoreTypes.h"
*/
import "C"

//export tc_profile_prepare
func tc_profile_prepare(document *C.char, handle *C.int32_t, settings **C.char) C.TCStatus {
	return C.TCStatus(guarded(func() tunnelStatus {
		if document == nil || handle == nil || settings == nil {
			return statusInvalidArgument
		}
		prepared, text, status := prepareProfile(C.GoString(document))
		if status == statusOK {
			*handle = C.int32_t(prepared)
			*settings = C.CString(text)
		}
		return status
	}))
}

//export tc_profile_attach
func tc_profile_attach(prepared, descriptor C.int32_t, handle *C.int32_t) C.TCStatus {
	return C.TCStatus(guarded(func() tunnelStatus {
		if handle == nil || descriptor < -1 {
			return statusInvalidArgument
		}
		started, status := attachProfile(int32(prepared), int(descriptor))
		if status == statusOK {
			*handle = C.int32_t(started)
		}
		return status
	}))
}

//export tc_profile_discard
func tc_profile_discard(prepared C.int32_t) C.TCStatus {
	return C.TCStatus(guarded(func() tunnelStatus { return discardProfile(int32(prepared)) }))
}
