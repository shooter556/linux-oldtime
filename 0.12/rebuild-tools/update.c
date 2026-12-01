#include <signal.h>
#include <unistd.h>

void sigalrm(int sig)
{
	signal(SIGALRM, sigalrm);
	alarm(30);
	sync();
}

int main(void)
{
	int i;

	signal(SIGTERM, SIG_IGN);
	signal(SIGINT, SIG_IGN);
	for (i = 0; i < 20; i++)
		close(i);
	chdir("/");
	sigalrm(SIGALRM);
	for (;;)
		pause();
}
