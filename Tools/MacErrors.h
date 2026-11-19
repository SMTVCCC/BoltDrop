/* Local stand-in for the missing CarbonCore/MacErrors.h (classic Mac OS error codes). */
#ifndef __MACERRORS__
#define __MACERRORS__
#include <MacTypes.h>
enum {
  unimpErr = -4, ioErr = -36, eofErr = -39, fnfErr = -43, dupFNErr = -48, opWrErr = -49,
  paramErr = -50, permErr = -54, nsvErr = -35, wPrErr = -44, fLckdErr = -45, vLckdErr = -46,
  fBsyErr = -47, dirFulErr = -33, dskFulErr = -34, bdNamErr = -37, fnOpnErr = -38, posErr = -40,
  tmfoErr = -42, rfNumErr = -51, gfpErr = -52, volOffLinErr = -53, nsDrvErr = -56, noMacDskErr = -57,
  extFSErr = -58, fsRnErr = -59, badMDBErr = -60, wrPermErr = -61, dirNFErr = -120, tmwdoErr = -121,
  badMovErr = -122, wrgVolTypErr = -123, volGoneErr = -124, afpAccessDenied = -5000,
  memFullErr = -108, nilHandleErr = -109, memWZErr = -111, memPurErr = -112, memAdrErr = -110,
  memAZErr = -113, memPCErr = -114, memBCErr = -115, memSCErr = -116, memLockedErr = -117,
  resNotFound = -192, resFNotFound = -193, addResFailed = -194, rmvResFailed = -196,
  resAttrErr = -198, mapReadErr = -199, userCanceledErr = -128, qErr = -1, vTypErr = -2,
  corErr = -3, abortErr = -27, notOpenErr = -28, unitTblFullErr = -29, dceExtErr = -30,
  badUnitErr = -21, unitEmptyErr = -22, openErr = -23, closErr = -24, dRemovErr = -25,
  dInstErr = -26, controlErr = -17, statusErr = -18, readErr = -19, writErr = -20,
  kMPIterationEndErr = -29275, kMPPrivilegedErr = -29276, kMPProcessCreatedErr = -29288,
  kMPProcessTerminatedErr = -29289, kMPTaskCreatedErr = -29290, kMPTaskBlockedErr = -29291,
  kMPTaskStoppedErr = -29292, kMPBlueBlockingErr = -29293, kMPDeletedErr = -29295,
  kMPTimeoutErr = -29296, kMPTaskAbortedErr = -29297, kMPInsufficientResourcesErr = -29298,
  kMPInvalidIDErr = -29299, errOSACantLaunch = -2753, errAEEventNotHandled = -1708,
  procNotFound = -600, threadTooManyReqsErr = -617, threadNotFoundErr = -618, threadProtocolErr = -619,
  kLocalesBufferTooSmallErr = -30001, kLocalesTableFormatErr = -30002, kLocalesDefaultDisplayStatus = -30029,
  kUTCUnderflowErr = -8850, kUTCOverflowErr = -8851, kIllegalClockValueErr = -8852,
  badComponentInstance = (int)0x80008001, badComponentSelector = (int)0x80008002,
  invalidComponentID = -3000, validInstancesExist = -3001, componentNotCaptured = -3002,
  componentDontRegister = -3003, unresolvedComponentDLLErr = -3004, retryComponentRegistrationErr = -3005,
  kRAInvalidParameter = -7100, noHardwareErr = -200, notEnoughHardwareErr = -201,
  cfragNoSymbolErr = -2804, cfragNoLibraryErr = -2801, kNSLBadReferenceErr = -4209
};
#endif
