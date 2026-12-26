/* PRIMES BELOW 100 */
#DEFINE SIZE 100
CHAR FLAGS[SIZE];
MAIN()
[[
  INT I,K;
  I=2;
  WHILE (I<SIZE) [[ FLAGS[I]=1; I++; ]]
  I=2;
  WHILE (I<SIZE) [[
    IF (FLAGS[I]) [[
      NUMBER(I); PUTCHAR(' ');
      K=I+I;
      WHILE (K<SIZE) [[ FLAGS[K]=0; K=K+I; ]]
    ]]
    I++;
  ]]
  GETCHAR();
]]
NUMBER(N) INT N;
[[
  IF (N/10) NUMBER(N/10);
  PUTCHAR(N%10+'0');
]]
