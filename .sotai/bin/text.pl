#!/usr/bin/perl
# Talk to a model server with the OpenAI API, without tools. curl does the sending.
#   text.pl ask <model> <most tokens to write> <most of them to think> <file ...>
#                                print the request. The files are the conversation: a question, its answer, a question ...
#   text.pl answer < reply       print the text of the answer. Fails when it is not complete
use strict;
use warnings;
use JSON::PP;

my $do = shift @ARGV // "";
if ($do eq "ask") {
  my ($model, $most, $think, @files) = @ARGV;
  my @said;
  for my $file (@files) {
    open my $in, "<:encoding(UTF-8)", $file or die "$file: $!\n";
    local $/;
    push @said, { role => @said % 2 ? "assistant" : "user", content => scalar <$in> };
  }
  print JSON::PP->new->utf8->canonical->encode({ model => $model, max_tokens => $most + 0,
    # llama.cpp obeys it. Other servers leave out what they do not know.
    thinking_budget_tokens => $think + 0, messages => \@said });
} elsif ($do eq "answer") {
  local $/;
  my $reply = eval { decode_json(<STDIN>) } or die "the server sent no JSON\n";
  my $first = $reply->{choices}[0] or die "the server sent no answer\n";
  my $why = $first->{finish_reason} // "";
  $why eq "stop" or die "the answer is not complete: $why\n";
  my $text = $first->{message}{content} // "";
  $text =~ /\S/ or die "the answer is empty\n";
  binmode STDOUT, ":encoding(UTF-8)";
  print $text;
} else { die "usage: text.pl ask <model> <tokens> <thinking tokens> <file ...> | answer\n" }
