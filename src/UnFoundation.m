//UnFoundation の実装（Linux / macOS 用）
//本物の Foundation を C の API で包むだけ
#import "UnFoundation.h"

#import <Foundation/Foundation.h>
#import <stdlib.h>
#import <string.h>
#import <pthread.h>

int rsiv_argc = 0;
char **rsiv_argv = NULL;

//GNUstep はプールが無いスレッドでの autorelease に警告を出すので、
//スレッドごとに1つ、終了まで drain しないプールを用意しておく
//（un_list_get が返す文字列の寿命もこれで保証される）
static pthread_key_t un_pool_key;
static pthread_once_t un_pool_once = PTHREAD_ONCE_INIT;

static void un_make_key(void) {
	pthread_key_create(&un_pool_key, NULL);
}

static void un_ensure_pool(void) {
	pthread_once(&un_pool_once, un_make_key);
	if (pthread_getspecific(un_pool_key) == NULL) {
		NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
		pthread_setspecific(un_pool_key, pool);
	}
}

struct UnStringList {
	NSMutableArray *array;
};

UnStringList *un_list_create(void) {
	un_ensure_pool();
	UnStringList *list = malloc(sizeof(UnStringList));
	list->array = [[NSMutableArray alloc] init];
	return list;
}

void un_list_add(UnStringList *list, const char *text) {
	un_ensure_pool();
	[list->array addObject:[NSString stringWithUTF8String:text]];
}

int un_list_count(UnStringList *list) {
	un_ensure_pool();
	return (int)[list->array count];
}

const char *un_list_get(UnStringList *list, int index) {
	un_ensure_pool();
	return [[list->array objectAtIndex:(NSUInteger)index] UTF8String];
}

void un_list_clear(UnStringList *list) {
	un_ensure_pool();
	[list->array removeAllObjects];
}

//自然順比較。両方数字の位置では数字の並びを数値として比べる（UnFoundation.c と同じ比較。Foundation を外すときにそのまま持っていけるよう素の C で書く）
static int natural_compare(const char *a, const char *b) {
	int zero_diff = 0;

	while (*a != '\0' && *b != '\0') {
		if (*a >= '0' && *a <= '9' && *b >= '0' && *b <= '9') {
			//先行ゼロを数えておく（数値が同じときの順位付けに使う）
			int a_zero = 0;
			int b_zero = 0;
			while (a[a_zero] == '0') a_zero++;
			while (b[b_zero] == '0') b_zero++;
			if (zero_diff == 0)
				zero_diff = a_zero - b_zero;

			const char *a_num = a + a_zero;
			const char *b_num = b + b_zero;
			int a_len = 0;
			int b_len = 0;
			while (a_num[a_len] >= '0' && a_num[a_len] <= '9') a_len++;
			while (b_num[b_len] >= '0' && b_num[b_len] <= '9') b_len++;

			//桁数が多い方が大きい
			if (a_len != b_len)
				return a_len - b_len;
			//桁数が同じなら辞書順で数値順になる
			for (int i = 0; i < a_len; i++) {
				if (a_num[i] != b_num[i])
					return (unsigned char)a_num[i] - (unsigned char)b_num[i];
			}

			a = a_num + a_len;
			b = b_num + b_len;
			continue;
		}

		if ((unsigned char)*a != (unsigned char)*b)
			return (unsigned char)*a - (unsigned char)*b;
		a++;
		b++;
	}

	if (*a != '\0') return 1;
	if (*b != '\0') return -1;
	//数値としては同じ並び（01 と 1 等）は先行ゼロが少ない方を前にする
	if (zero_diff != 0) return zero_diff;
	return strcmp(a, b);
}

static NSComparisonResult natural_compare_func(id a, id b, void *context) {
	int diff = natural_compare([(NSString *)a UTF8String], [(NSString *)b UTF8String]);
	if (diff < 0) return NSOrderedAscending;
	if (diff > 0) return NSOrderedDescending;
	return NSOrderedSame;
}

void un_list_sort_natural(UnStringList *list) {
	un_ensure_pool();
	[list->array sortUsingFunction:natural_compare_func context:NULL];
}

int un_arg_count(void) {
	un_ensure_pool();
	return (int)[[[NSProcessInfo processInfo] arguments] count];
}

const char *un_arg_get(int index) {
	un_ensure_pool();
	return [[[[NSProcessInfo processInfo] arguments] objectAtIndex:(NSUInteger)index] UTF8String];
}
